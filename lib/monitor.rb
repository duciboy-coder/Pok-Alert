# frozen_string_literal: true

require 'time'
require 'thread'
require_relative 'scrapers'

module PokeAlert
  class Monitor
    attr_reader :state

    def initialize(db, notifier)
      @db = db
      @notifier = notifier
      @mutex = Mutex.new
      @running = false
      @scanning = false
      @thread = nil
      @state = {
        scanning: false,
        progress_current: 0,
        progress_total: 0,
        current_store: nil,
        last_full_scan_at: nil,
        next_scan_at: nil
      }
    end

    def start
      return if @running

      @running = true
      @thread = Thread.new { scheduler_loop }
    end

    def stop
      @running = false
      @thread&.kill
    end

    def status
      @mutex.synchronize { @state.dup }
    end

    def trigger_full_scan_async
      return false if @mutex.synchronize { @scanning }

      Thread.new { scan_all_stores }
      true
    end

    def scan_single_store(store_id)
      store = @db.get_store(store_id)
      return { ok: false, error: 'Magasin introuvable' } unless store

      result = process_store(store)
      @notifier.broadcast_sse('scan_done', { store_id: store_id, result: result })
      result
    end

    def scan_all_stores
      already = @mutex.synchronize do
        return if @scanning
        @scanning = true
        false
      end
      return if already

      stores = @db.get_stores.select { |s| s['enabled'].to_i == 1 }
      total = stores.length
      completed = 0

      update_state(scanning: true, progress_current: 0, progress_total: total, current_store: 'Démarrage...')

      queue = Queue.new
      stores.each { |s| queue << s }

      worker_count = [6, total].min
      worker_count = 1 if worker_count < 1

      workers = Array.new(worker_count) do
        Thread.new do
          loop do
            store = begin
                      queue.pop(true)
                    rescue ThreadError
                      nil
                    end
            break unless store

            update_state(current_store: store['name'])
            begin
              process_store(store)
            rescue StandardError => e
              @db.update_store_status(store['id'], status: 'error', message: "Erreur: #{e.message[0, 120]}")
            end

            @mutex.synchronize do
              completed += 1
              @state[:progress_current] = completed
            end
            @notifier.broadcast_sse('scan_status', status)
          end
        end
      end

      workers.each(&:join)

      settings = @db.get_settings
      interval = [30, (settings['scan_interval_seconds'] || 120).to_i].max
      now_utc = Time.now.utc
      update_state(
        scanning: false,
        progress_current: total,
        progress_total: total,
        current_store: nil,
        last_full_scan_at: now_utc.iso8601,
        next_scan_at: (now_utc + interval).iso8601
      )
      @notifier.broadcast_sse('scan_done', { full: true, stats: @db.get_stats })
    ensure
      @mutex.synchronize { @scanning = false }
    end

    def process_store(store)
      result = Scrapers.scrape_store(store)
      now = Time.now.utc.iso8601

      unless result[:ok]
        st = result[:blocked] ? 'blocked' : 'error'
        @db.update_store_status(
          store['id'],
          status: st,
          message: result[:message] || 'Échec du scan'
        )
        return { ok: false, store_id: store['id'], status: st, message: result[:message] }
      end

      scraped = (result[:products] || []).select { |p| p[:language] == 'FR' }
      prev_map = @db.get_store_products_map(store['id'])
      baseline_done = store['baseline_done'].to_i == 1
      watchlist = @db.get_watchlist
      followed_map = @db.followed_product_ids_map

      to_save = []
      events_created = []
      seen_ids = {}

      scraped.each do |item|
        seen_ids[item[:id]] = true
        prev = prev_map[item[:id]]
        is_followed = followed_map.key?(item[:id])
        matched_kw = is_followed ? 'Produit suivi' : match_watchlist(item, watchlist)

        record = item.merge(
          first_seen_at: prev ? prev['first_seen_at'] : now,
          last_seen_at: now,
          last_restocked_at: prev ? prev['last_restocked_at'] : nil
        )

        if baseline_done
          if prev.nil?
            if item[:in_stock] == 1 || item[:is_preorder] == 1
              ev_type = item[:is_preorder] == 1 ? 'PREORDER' : 'NEW_PRODUCT'
              record[:last_restocked_at] = now
              ev = create_and_notify_event(ev_type, store, item, nil, matched_kw, now)
              events_created << ev if ev
            end
          else
            was_in_stock = prev['in_stock'].to_i == 1
            now_in_stock = item[:in_stock] == 1

            if !was_in_stock && now_in_stock
              record[:last_restocked_at] = now
              ev = create_and_notify_event('RESTOCK', store, item, prev['price_chf'], matched_kw, now)
              events_created << ev if ev
            elsif was_in_stock && !now_in_stock
              # Log out-of-stock silently in feed history
              @db.insert_event(
                event_type: 'OUT_OF_STOCK',
                store_id: store['id'],
                store_name: store['name'],
                store_type: store['store_type'],
                product_id: item[:id],
                product_title: item[:title],
                product_url: item[:url],
                image_url: item[:image_url],
                price_chf: item[:price_chf],
                old_price_chf: prev['price_chf'],
                category: item[:category],
                language: item[:language],
                is_sealed: item[:is_sealed],
                matched_keyword: matched_kw,
                created_at: now
              )
            elsif now_in_stock && prev['price_chf'] && item[:price_chf]
              old_p = prev['price_chf'].to_f
              new_p = item[:price_chf].to_f
              if old_p > 0 && new_p > 0 && new_p <= (old_p * 0.95)
                ev = create_and_notify_event('PRICE_DROP', store, item, old_p, matched_kw, now)
                events_created << ev if ev
              end
            end
          end
        end

        to_save << record
      end

      @db.save_products_batch(to_save)

      # If we fetched the complete catalog via Shopify/WooCommerce API (and count didn't collapse
      # due to partial pagination/throttling), mark vanished in-stock products as out-of-stock.
      safe_to_mark_vanished = result[:complete_catalog] &&
                              %w[shopify woocommerce].include?(result[:adapter]) &&
                              !scraped.empty? &&
                              (prev_map.length < 10 || scraped.length >= (prev_map.length * 0.5))

      if safe_to_mark_vanished
        disappeared_ids = []
        prev_map.each do |pid, prev|
          next unless prev['in_stock'].to_i == 1
          next if seen_ids[pid]

          disappeared_ids << pid
          next unless baseline_done

          @db.insert_event(
            event_type: 'OUT_OF_STOCK',
            store_id: store['id'],
            store_name: store['name'],
            store_type: store['store_type'],
            product_id: pid,
            product_title: prev['title'],
            product_url: prev['url'],
            image_url: prev['image_url'],
            price_chf: prev['price_chf'],
            old_price_chf: prev['price_chf'],
            category: prev['category'],
            language: prev['language'],
            is_sealed: prev['is_sealed'],
            matched_keyword: nil,
            created_at: now
          )
        end
        @db.mark_products_out_of_stock(disappeared_ids) unless disappeared_ids.empty?
      end

      in_stock_cnt = scraped.count { |p| p[:in_stock] == 1 }
      @db.update_store_status(
        store['id'],
        status: 'ok',
        message: result[:message],
        detected_adapter: result[:adapter],
        products_count: scraped.length,
        in_stock_count: in_stock_cnt,
        baseline_done: scraped.empty? ? store['baseline_done'].to_i : 1
      )

      {
        ok: true,
        store_id: store['id'],
        adapter: result[:adapter],
        products_count: scraped.length,
        in_stock_count: in_stock_cnt,
        events_count: events_created.length
      }
    end

    def simulate_restock_event(sync_channels: false)
      now = Time.now.utc.iso8601
      ev = @db.insert_event(
        event_type: 'RESTOCK',
        store_id: 'poke-swiss',
        store_name: 'Poké-Swiss (Test)',
        store_type: 'independant',
        product_id: "demo::#{Time.now.to_i}",
        product_title: 'Coffret Dresseur d’Élite (ETB) — Évolutions Prismatiques (FR) [Simulation]',
        product_url: 'https://poke-swiss.ch',
        image_url: nil,
        price_chf: 64.90,
        old_price_chf: 69.90,
        category: 'ETB',
        language: 'FR',
        is_sealed: 1,
        matched_keyword: 'Évolutions Prismatiques',
        created_at: now
      )
      channels = ev ? @notifier.notify_event(ev, sync_channels: sync_channels) : nil
      sync_channels ? { event: ev, channels: channels } : ev
    end

    private

    def create_and_notify_event(event_type, store, item, old_price, matched_kw, now)
      ev = @db.insert_event(
        event_type: event_type,
        store_id: store['id'],
        store_name: store['name'],
        store_type: store['store_type'],
        product_id: item[:id],
        product_title: item[:title],
        product_url: item[:url],
        image_url: item[:image_url],
        price_chf: item[:price_chf],
        old_price_chf: old_price,
        category: item[:category],
        language: item[:language],
        is_sealed: item[:is_sealed],
        matched_keyword: matched_kw,
        created_at: now
      )
      @notifier.notify_event(ev) if ev
      ev
    end

    def match_watchlist(item, watchlist)
      title_norm = Classifier.normalize(item[:title])
      set_norm = Classifier.normalize(item[:set_name])
      watchlist.each do |w|
        kw = Classifier.normalize(w['keyword']).strip
        next if kw.empty?
        next unless title_norm.include?(kw) || set_norm.include?(kw)

        cat = w['category'].to_s
        next if !cat.empty? && cat != 'ALL' && item[:category] != cat

        max_p = w['max_price_chf']
        next if max_p && max_p.to_f > 0 && item[:price_chf] && item[:price_chf].to_f > max_p.to_f

        return w['keyword']
      end
      nil
    end

    def update_state(changes)
      @mutex.synchronize { @state.merge!(changes) }
      @notifier.broadcast_sse('scan_status', status)
    end

    def scheduler_loop
      # Small initial delay so HTTP server is immediately responsive
      sleep 2
      while @running
        settings = @db.get_settings
        interval = [30, (settings['scan_interval_seconds'] || 120).to_i].max
        if settings['auto_scan_enabled'] == 'true'
          scan_all_stores
        end

        # Sleep in 2-second chunks so changes or shutdown respond fast
        slept = 0
        while @running && slept < interval
          sleep 2
          slept += 2
          new_settings = @db.get_settings
          interval = [30, (new_settings['scan_interval_seconds'] || 120).to_i].max
        end
      end
    end
  end
end
