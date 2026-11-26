#!/usr/bin/env ruby
# frozen_string_literal: true

Encoding.default_external = Encoding::UTF_8
Encoding.default_internal = Encoding::UTF_8

require 'webrick'
require 'json'
require 'uri'
require 'cgi'
require 'securerandom'

require_relative 'lib/db'
require_relative 'lib/stores_seed'
require_relative 'lib/notifier'
require_relative 'lib/monitor'

module PokeAlert
  class AppServer
    attr_reader :port, :db, :notifier, :monitor

    def initialize(port: 4567, db_path: nil, auto_start_monitor: true)
      @port = port
      @root_dir = File.expand_path(__dir__)
      @public_dir = File.join(@root_dir, 'public')
      @db_path = db_path || File.join(@root_dir, 'data', 'pokealert.db')

      @db = DB.new(@db_path)
      @db.upsert_stores_batch(SWISS_STORES)

      @notifier = Notifier.new(@db)
      @monitor = Monitor.new(@db, @notifier)
      @auto_start_monitor = auto_start_monitor
    end

    def build_webrick
      server = WEBrick::HTTPServer.new(
        Port: @port,
        BindAddress: '127.0.0.1',
        Logger: WEBrick::Log.new($stderr, WEBrick::Log::WARN),
        AccessLog: []
      )

      # --- SSE REAL-TIME STREAM ---
      server.mount_proc '/api/stream' do |_req, res|
        reader, writer = IO.pipe
        writer.sync = true
        res.status = 200
        res['Content-Type'] = 'text/event-stream; charset=utf-8'
        res['Cache-Control'] = 'no-cache'
        res['Connection'] = 'keep-alive'
        res['X-Accel-Buffering'] = 'no'
        res.chunked = true
        res.body = reader

        @notifier.register_sse_client(writer)
        Thread.new do
          begin
            writer.write("event: connected\ndata: #{{ status: @monitor.status, stats: @db.get_stats }.to_json}\n\n")
            writer.flush
            loop do
              sleep 15
              writer.write(": heartbeat\n\n")
              writer.flush
            end
          rescue StandardError
            # Client disconnected
          ensure
            @notifier.unregister_sse_client(writer)
            begin
              writer.close
            rescue StandardError
              nil
            end
          end
        end
      end

      # --- REST API ROUTER ---
      server.mount_proc '/api' do |req, res|
        handle_api(req, res)
      end

      # --- STATIC FILES ---
      server.mount '/', WEBrick::HTTPServlet::FileHandler, @public_dir, { FancyIndexing: false }

      server
    end

    def start
      @monitor.start if @auto_start_monitor
      @webrick = build_webrick

      begin
        trap('INT') { shutdown }
      rescue ArgumentError
        nil
      end
      begin
        trap('TERM') { shutdown }
      rescue ArgumentError
        nil
      end

      puts "======================================================"
      puts "  PokéAlert CH 🇨🇭 — Surveillance Restocks Pokémon TCG"
      puts "  Dashboard : http://127.0.0.1:#{@port}"
      puts "  Base SQLite : #{@db_path}"
      puts "======================================================"
      $stdout.flush

      @webrick.start
    end

    def shutdown
      @monitor.stop
      @webrick&.shutdown
    end

    private

    def handle_api(req, res)
      path = req.path.sub(%r{\A/api}, '')
      method = req.request_method
      params = parse_query(req.query_string)

      case [method, path]
      when ['GET', '/health']
        json_response(res, { ok: true, time: Time.now.utc.iso8601 })

      when ['GET', '/overview']
        json_response(res, {
          stats: @db.get_stats,
          monitor: @monitor.status,
          settings: @db.get_settings,
          sets: Classifier.sets_metadata
        })

      when ['GET', '/events']
        events = @db.get_events(
          limit: (params['limit'] || 100).to_i,
          since_id: params['since_id'] ? params['since_id'].to_i : nil,
          event_type: params['event_type'],
          store_type: params['store_type'],
          french_only: params['french_only'] == 'true',
          sealed_only: params['sealed_only'] == 'true',
          anti_scalper: params['anti_scalper'] == 'true'
        )
        json_response(res, { events: events })

      when ['POST', '/events/read']
        @db.mark_all_events_read
        json_response(res, { ok: true })

      when ['GET', '/products']
        products = @db.get_products(
          search: params['search'],
          stock: params['stock'],
          store_id: params['store_id'],
          store_type: params['store_type'],
          category: params['category'],
          language: params['language'],
          set_name: params['set_name'],
          sealed_only: params['sealed_only'] != 'false',
          anti_scalper: params['anti_scalper'] == 'true',
          followed_only: params['followed_only'] == 'true',
          grouped: params['grouped'] != 'false',
          max_price: params['max_price'],
          sort: params['sort'] || 'restocked',
          limit: (params['limit'] || 250).to_i
        )
        json_response(res, { products: products, total: products.length })

      when ['GET', '/followed']
        json_response(res, { followed: @db.get_followed_products })

      when ['GET', '/calendar']
        json_response(res, { releases: @db.get_calendar_releases })

      when ['GET', '/stores']
        json_response(res, { stores: @db.get_stores })

      when ['POST', '/stores']
        body = parse_json_body(req)
        name = body['name'].to_s.strip
        url = body['url'].to_s.strip
        return json_response(res, { error: 'Nom et URL obligatoires' }, 400) if name.empty? || url.empty?

        url = "https://#{url}" unless url.start_with?('http://', 'https://')
        scan_url = body['scan_url'].to_s.strip
        scan_url = url if scan_url.empty?
        scan_url = "https://#{scan_url}" unless scan_url.start_with?('http://', 'https://')

        slug = name.downcase.gsub(/[^a-z0-9]+/, '-').gsub(/\A-|-\z/, '')
        slug = "shop-#{SecureRandom.hex(3)}" if slug.empty?
        slug = "#{slug}-#{SecureRandom.hex(2)}" if @db.get_store(slug)

        @db.upsert_store(
          id: slug,
          name: name,
          url: url,
          scan_url: scan_url,
          store_type: %w[independant grande_enseigne].include?(body['store_type']) ? body['store_type'] : 'independant',
          canton: body['canton'].to_s.strip.empty? ? 'Suisse' : body['canton'].to_s.strip,
          adapter: %w[auto shopify woocommerce html].include?(body['adapter']) ? body['adapter'] : 'auto',
          enabled: true,
          default_french: body['default_french'] != false
        )
        created = @db.get_store(slug)
        Thread.new { @monitor.scan_single_store(slug) } if body['scan_now'] != false
        json_response(res, { ok: true, store: created }, 201)

      when ['POST', '/scan']
        started = @monitor.trigger_full_scan_async
        json_response(res, { ok: true, started: started, status: @monitor.status })

      when ['GET', '/watchlist']
        json_response(res, { watchlist: @db.get_watchlist })

      when ['POST', '/watchlist']
        body = parse_json_body(req)
        kw = body['keyword'].to_s.strip
        return json_response(res, { error: 'Mot-clé obligatoire' }, 400) if kw.empty?

        max_p = body['max_price_chf'] && !body['max_price_chf'].to_s.strip.empty? ? body['max_price_chf'].to_f : nil
        item = @db.add_watchlist_item(keyword: kw, max_price_chf: max_p, category: body['category'] || 'ALL')
        json_response(res, { ok: true, item: item }, 201)

      when ['GET', '/settings']
        json_response(res, { settings: @db.get_settings })

      when ['PUT', '/settings'], ['POST', '/settings']
        body = parse_json_body(req)
        updated = @db.update_settings(body)
        json_response(res, { ok: true, settings: updated })

      when ['POST', '/test-notification']
        result = @monitor.simulate_restock_event(sync_channels: true)
        json_response(res, { ok: true, event: result[:event], channels: result[:channels] })

      else
        handle_dynamic_api(method, path, req, res, params)
      end
    rescue StandardError => e
      json_response(res, { error: e.message }, 500)
    end

    def handle_dynamic_api(method, path, req, res, params = {})
      if method == 'GET' && path =~ %r{\A/products/([^/]+)/compare\z}
        product_id = CGI.unescape(Regexp.last_match(1))
        data = @db.compare_product(product_id, include_other_languages: params['all_languages'] == 'true')
        return json_response(res, { error: 'Produit introuvable' }, 404) unless data

        json_response(res, data)
      elsif method == 'POST' && path =~ %r{\A/products/([^/]+)/follow\z}
        product_id = CGI.unescape(Regexp.last_match(1))
        body = parse_json_body(req)
        target_p = body['target_price_chf'] && !body['target_price_chf'].to_s.strip.empty? ? body['target_price_chf'].to_f : nil
        item = @db.follow_product(product_id, target_price_chf: target_p)
        return json_response(res, { error: 'Produit introuvable' }, 404) unless item

        json_response(res, { ok: true, followed: item })
      elsif method == 'DELETE' && path =~ %r{\A/products/([^/]+)/follow\z}
        product_id = CGI.unescape(Regexp.last_match(1))
        @db.unfollow_product(product_id)
        json_response(res, { ok: true })
      elsif method == 'POST' && path =~ %r{\A/stores/([^/]+)/toggle\z}
        store_id = CGI.unescape(Regexp.last_match(1))
        body = parse_json_body(req)
        store = @db.toggle_store(store_id, body['enabled'] == true || body['enabled'].to_i == 1)
        return json_response(res, { error: 'Magasin introuvable' }, 404) unless store

        json_response(res, { ok: true, store: store })
      elsif method == 'POST' && path =~ %r{\A/stores/([^/]+)/scan\z}
        store_id = CGI.unescape(Regexp.last_match(1))
        store = @db.get_store(store_id)
        return json_response(res, { error: 'Magasin introuvable' }, 404) unless store

        Thread.new { @monitor.scan_single_store(store_id) }
        json_response(res, { ok: true, message: "Scan de #{store['name']} lancé" })
      elsif method == 'DELETE' && path =~ %r{\A/stores/([^/]+)\z}
        store_id = CGI.unescape(Regexp.last_match(1))
        @db.delete_store(store_id)
        json_response(res, { ok: true })
      elsif method == 'DELETE' && path =~ %r{\A/watchlist/(\d+)\z}
        @db.delete_watchlist_item(Regexp.last_match(1).to_i)
        json_response(res, { ok: true })
      else
        json_response(res, { error: "Route introuvable: #{method} /api#{path}" }, 404)
      end
    end

    def parse_query(qs)
      return {} if qs.nil? || qs.empty?

      result = {}
      CGI.parse(qs).each { |k, v| result[k] = v.first }
      result
    end

    def parse_json_body(req)
      return {} if req.body.nil? || req.body.strip.empty?

      JSON.parse(req.body)
    rescue JSON::ParserError
      {}
    end

    def json_response(res, data, status = 200)
      res.status = status
      res['Content-Type'] = 'application/json; charset=utf-8'
      res['Cache-Control'] = 'no-store'
      res.body = data.to_json
    end
  end
end

if __FILE__ == $PROGRAM_NAME
  port = (ARGV[0] || ENV['PORT'] || 4567).to_i
  PokeAlert::AppServer.new(port: port).start
end
