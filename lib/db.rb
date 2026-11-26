# frozen_string_literal: true

Encoding.default_external = Encoding::UTF_8

require 'json'
require 'open3'
require 'fileutils'
require 'time'
require 'date'
require_relative 'classifier'
require_relative 'calendar_data'
require_relative 'series_catalog'

module PokeAlert
  class DB
    attr_reader :db_path

    def initialize(db_path)
      @db_path = db_path
      FileUtils.mkdir_p(File.dirname(db_path))
      @mutex = Mutex.new
      setup_schema
    end

    def sql_escape(val)
      return 'NULL' if val.nil?
      return val.to_s if val.is_a?(Integer) || val.is_a?(Float)
      return val ? '1' : '0' if val == true || val == false

      "'#{val.to_s.gsub("'", "''")}'"
    end

    def execute(sql)
      @mutex.synchronize do
        out, err, status = Open3.capture3('sqlite3', '-batch', '-bail', '-cmd', '.timeout 5000', @db_path, stdin_data: "#{sql}\n")
        unless status.success?
          raise "SQLite execute error: #{err.strip} | SQL: #{sql[0, 300]}"
        end
        out
      end
    end

    def query(sql)
      @mutex.synchronize do
        out, err, status = Open3.capture3('sqlite3', '-batch', '-bail', '-json', '-cmd', '.timeout 5000', @db_path, stdin_data: "#{sql};\n")
        unless status.success?
          raise "SQLite query error: #{err.strip} | SQL: #{sql[0, 300]}"
        end
        trimmed = out.strip
        return [] if trimmed.empty?

        JSON.parse(trimmed)
      end
    end

    def query_one(sql)
      query(sql).first
    end

    def setup_schema
      execute(<<~SQL)
        PRAGMA journal_mode=WAL;
        PRAGMA foreign_keys=ON;

        CREATE TABLE IF NOT EXISTS stores (
          id TEXT PRIMARY KEY,
          name TEXT NOT NULL,
          url TEXT NOT NULL,
          scan_url TEXT,
          store_type TEXT NOT NULL DEFAULT 'independant',
          canton TEXT DEFAULT 'Suisse',
          adapter TEXT NOT NULL DEFAULT 'auto',
          detected_adapter TEXT,
          enabled INTEGER NOT NULL DEFAULT 1,
          baseline_done INTEGER NOT NULL DEFAULT 0,
          status TEXT DEFAULT 'idle',
          status_message TEXT DEFAULT 'En attente du premier scan',
          last_scanned_at TEXT,
          products_count INTEGER DEFAULT 0,
          in_stock_count INTEGER DEFAULT 0,
          default_french INTEGER DEFAULT 1,
          created_at TEXT NOT NULL
        );

        CREATE TABLE IF NOT EXISTS products (
          id TEXT PRIMARY KEY,
          store_id TEXT NOT NULL,
          external_id TEXT NOT NULL,
          title TEXT NOT NULL,
          url TEXT NOT NULL,
          image_url TEXT,
          price_chf REAL,
          compare_at_price REAL,
          in_stock INTEGER NOT NULL DEFAULT 0,
          is_preorder INTEGER NOT NULL DEFAULT 0,
          category TEXT NOT NULL DEFAULT 'Autre',
          language TEXT NOT NULL DEFAULT 'FR',
          is_sealed INTEGER NOT NULL DEFAULT 1,
          set_name TEXT,
          first_seen_at TEXT NOT NULL,
          last_seen_at TEXT NOT NULL,
          last_restocked_at TEXT,
          FOREIGN KEY (store_id) REFERENCES stores(id) ON DELETE CASCADE
        );

        CREATE INDEX IF NOT EXISTS idx_products_store ON products(store_id);
        CREATE INDEX IF NOT EXISTS idx_products_stock ON products(in_stock);
        CREATE INDEX IF NOT EXISTS idx_products_lang ON products(language);
        CREATE INDEX IF NOT EXISTS idx_products_category ON products(category);

        CREATE TABLE IF NOT EXISTS events (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          event_type TEXT NOT NULL,
          store_id TEXT NOT NULL,
          store_name TEXT NOT NULL,
          store_type TEXT NOT NULL,
          product_id TEXT NOT NULL,
          product_title TEXT NOT NULL,
          product_url TEXT NOT NULL,
          image_url TEXT,
          price_chf REAL,
          old_price_chf REAL,
          category TEXT,
          language TEXT,
          is_sealed INTEGER DEFAULT 1,
          matched_keyword TEXT,
          created_at TEXT NOT NULL,
          read INTEGER NOT NULL DEFAULT 0
        );

        CREATE INDEX IF NOT EXISTS idx_events_created ON events(created_at DESC);
        CREATE INDEX IF NOT EXISTS idx_events_type ON events(event_type);

        CREATE TABLE IF NOT EXISTS watchlist (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          keyword TEXT NOT NULL,
          max_price_chf REAL,
          category TEXT DEFAULT 'ALL',
          notify_priority INTEGER NOT NULL DEFAULT 1,
          created_at TEXT NOT NULL
        );

        CREATE TABLE IF NOT EXISTS followed_products (
          product_id TEXT PRIMARY KEY,
          title TEXT NOT NULL,
          store_id TEXT NOT NULL,
          store_name TEXT NOT NULL,
          url TEXT NOT NULL,
          target_price_chf REAL,
          created_at TEXT NOT NULL
        );

        CREATE TABLE IF NOT EXISTS settings (
          key TEXT PRIMARY KEY,
          value TEXT NOT NULL
        );
      SQL

      seed_default_settings
      seed_default_watchlist
    end

    def seed_default_settings
      defaults = {
        'scan_interval_seconds' => '180',
        'auto_scan_enabled' => 'true',
        'macos_notifications' => 'true',
        'browser_notifications' => 'true',
        'sound_enabled' => 'true',
        'filter_french_only' => 'true',
        'filter_sealed_only' => 'true',
        'filter_anti_scalper' => 'false',
        'notify_new_product' => 'true',
        'notify_restock' => 'true',
        'notify_preorder' => 'true',
        'notify_price_drop' => 'false',
        'discord_webhook_url' => '',
        'telegram_bot_token' => '',
        'telegram_chat_id' => ''
      }
      stmts = defaults.map do |k, v|
        "INSERT OR IGNORE INTO settings (key, value) VALUES (#{sql_escape(k)}, #{sql_escape(v)});"
      end
      execute(stmts.join("\n"))
    end

    def seed_default_watchlist
      row = query_one('SELECT COUNT(*) AS cnt FROM watchlist')
      return if row && row['cnt'].to_i > 0

      now = Time.now.utc.iso8601
      defaults = [
        ['Coffret Dresseur d\'Élite', 85.0, 'ETB'],
        ['Évolutions Prismatiques', nil, 'ALL'],
        ['151', nil, 'ALL'],
        ['Display', 220.0, 'Display']
      ]
      stmts = defaults.map do |kw, max_p, cat|
        "INSERT INTO watchlist (keyword, max_price_chf, category, notify_priority, created_at) VALUES (#{sql_escape(kw)}, #{sql_escape(max_p)}, #{sql_escape(cat)}, 1, #{sql_escape(now)});"
      end
      execute(stmts.join("\n"))
    end

    def get_settings
      rows = query('SELECT key, value FROM settings')
      result = {}
      rows.each { |r| result[r['key']] = r['value'] }
      result
    end

    def update_settings(hash)
      stmts = hash.map do |k, v|
        "INSERT OR REPLACE INTO settings (key, value) VALUES (#{sql_escape(k.to_s)}, #{sql_escape(v.to_s)});"
      end
      execute(stmts.join("\n")) unless stmts.empty?
      get_settings
    end

    def upsert_stores_batch(stores)
      return if stores.nil? || stores.empty?

      now = Time.now.utc.iso8601
      stmts = ['BEGIN TRANSACTION;']
      stores.each do |store|
        stmts << <<~SQL
          INSERT INTO stores (
            id, name, url, scan_url, store_type, canton, adapter, enabled, default_french, created_at
          ) VALUES (
            #{sql_escape(store[:id])},
            #{sql_escape(store[:name])},
            #{sql_escape(store[:url])},
            #{sql_escape(store[:scan_url])},
            #{sql_escape(store[:store_type] || 'independant')},
            #{sql_escape(store[:canton] || 'Suisse')},
            #{sql_escape(store[:adapter] || 'auto')},
            #{sql_escape(store.key?(:enabled) ? store[:enabled] : true)},
            #{sql_escape(store.key?(:default_french) ? store[:default_french] : true)},
            #{sql_escape(now)}
          )
          ON CONFLICT(id) DO UPDATE SET
            scan_url = COALESCE(excluded.scan_url, stores.scan_url),
            adapter = CASE WHEN excluded.adapter IN ('shopify','woocommerce') THEN excluded.adapter ELSE stores.adapter END,
            detected_adapter = CASE WHEN excluded.adapter IN ('shopify','woocommerce') THEN excluded.adapter ELSE stores.detected_adapter END;
        SQL
      end
      stmts << 'COMMIT;'
      execute(stmts.join("\n"))
    end

    def upsert_store(store)
      now = Time.now.utc.iso8601
      execute(<<~SQL)
        INSERT INTO stores (
          id, name, url, scan_url, store_type, canton, adapter, enabled, default_french, created_at
        ) VALUES (
          #{sql_escape(store[:id])},
          #{sql_escape(store[:name])},
          #{sql_escape(store[:url])},
          #{sql_escape(store[:scan_url])},
          #{sql_escape(store[:store_type] || 'independant')},
          #{sql_escape(store[:canton] || 'Suisse')},
          #{sql_escape(store[:adapter] || 'auto')},
          #{sql_escape(store.key?(:enabled) ? store[:enabled] : true)},
          #{sql_escape(store.key?(:default_french) ? store[:default_french] : true)},
          #{sql_escape(now)}
        )
        ON CONFLICT(id) DO UPDATE SET
          scan_url = COALESCE(excluded.scan_url, stores.scan_url),
          adapter = CASE WHEN excluded.adapter IN ('shopify','woocommerce') THEN excluded.adapter ELSE stores.adapter END,
          detected_adapter = CASE WHEN excluded.adapter IN ('shopify','woocommerce') THEN excluded.adapter ELSE stores.detected_adapter END;
      SQL
    end

    def get_stores
      query('SELECT * FROM stores ORDER BY store_type ASC, name ASC')
    end

    def get_store(id)
      query_one("SELECT * FROM stores WHERE id = #{sql_escape(id)}")
    end

    def update_store_status(store_id, status:, message:, detected_adapter: nil, products_count: nil, in_stock_count: nil, baseline_done: nil)
      now = Time.now.utc.iso8601
      sets = [
        "status = #{sql_escape(status)}",
        "status_message = #{sql_escape(message)}",
        "last_scanned_at = #{sql_escape(now)}"
      ]
      sets << "detected_adapter = #{sql_escape(detected_adapter)}" unless detected_adapter.nil?
      sets << "products_count = #{sql_escape(products_count)}" unless products_count.nil?
      sets << "in_stock_count = #{sql_escape(in_stock_count)}" unless in_stock_count.nil?
      sets << "baseline_done = #{sql_escape(baseline_done)}" unless baseline_done.nil?

      execute("UPDATE stores SET #{sets.join(', ')} WHERE id = #{sql_escape(store_id)};")
    end

    def toggle_store(store_id, enabled)
      execute("UPDATE stores SET enabled = #{sql_escape(enabled ? 1 : 0)} WHERE id = #{sql_escape(store_id)};")
      get_store(store_id)
    end

    def delete_store(store_id)
      execute("DELETE FROM products WHERE store_id = #{sql_escape(store_id)}; DELETE FROM stores WHERE id = #{sql_escape(store_id)};")
    end

    def get_store_products_map(store_id)
      rows = query("SELECT * FROM products WHERE store_id = #{sql_escape(store_id)}")
      map = {}
      rows.each { |r| map[r['id']] = r }
      map
    end

    def mark_products_out_of_stock(product_ids)
      return if product_ids.nil? || product_ids.empty?

      ids_sql = product_ids.map { |id| sql_escape(id) }.join(', ')
      execute("UPDATE products SET in_stock = 0 WHERE id IN (#{ids_sql});")
    end

    def save_products_batch(products_to_upsert)
      return if products_to_upsert.empty?

      stmts = ['BEGIN TRANSACTION;']
      products_to_upsert.each do |p|
        stmts << <<~SQL
          INSERT INTO products (
            id, store_id, external_id, title, url, image_url, price_chf, compare_at_price,
            in_stock, is_preorder, category, language, is_sealed, set_name,
            first_seen_at, last_seen_at, last_restocked_at
          ) VALUES (
            #{sql_escape(p[:id])},
            #{sql_escape(p[:store_id])},
            #{sql_escape(p[:external_id])},
            #{sql_escape(p[:title])},
            #{sql_escape(p[:url])},
            #{sql_escape(p[:image_url])},
            #{sql_escape(p[:price_chf])},
            #{sql_escape(p[:compare_at_price])},
            #{sql_escape(p[:in_stock])},
            #{sql_escape(p[:is_preorder])},
            #{sql_escape(p[:category])},
            #{sql_escape(p[:language])},
            #{sql_escape(p[:is_sealed])},
            #{sql_escape(p[:set_name])},
            #{sql_escape(p[:first_seen_at])},
            #{sql_escape(p[:last_seen_at])},
            #{sql_escape(p[:last_restocked_at])}
          )
          ON CONFLICT(id) DO UPDATE SET
            title = excluded.title,
            url = excluded.url,
            image_url = COALESCE(excluded.image_url, products.image_url),
            price_chf = COALESCE(excluded.price_chf, products.price_chf),
            compare_at_price = excluded.compare_at_price,
            in_stock = excluded.in_stock,
            is_preorder = excluded.is_preorder,
            category = excluded.category,
            language = excluded.language,
            is_sealed = excluded.is_sealed,
            set_name = excluded.set_name,
            last_seen_at = excluded.last_seen_at,
            last_restocked_at = COALESCE(excluded.last_restocked_at, products.last_restocked_at);
        SQL
      end
      stmts << 'COMMIT;'
      execute(stmts.join("\n"))
    end

    def insert_event(ev)
      now = ev[:created_at] || Time.now.utc.iso8601
      row = query_one(<<~SQL)
        INSERT INTO events (
          event_type, store_id, store_name, store_type, product_id, product_title,
          product_url, image_url, price_chf, old_price_chf, category, language,
          is_sealed, matched_keyword, created_at, read
        ) VALUES (
          #{sql_escape(ev[:event_type])},
          #{sql_escape(ev[:store_id])},
          #{sql_escape(ev[:store_name])},
          #{sql_escape(ev[:store_type])},
          #{sql_escape(ev[:product_id])},
          #{sql_escape(ev[:product_title])},
          #{sql_escape(ev[:product_url])},
          #{sql_escape(ev[:image_url])},
          #{sql_escape(ev[:price_chf])},
          #{sql_escape(ev[:old_price_chf])},
          #{sql_escape(ev[:category])},
          #{sql_escape(ev[:language])},
          #{sql_escape(ev[:is_sealed])},
          #{sql_escape(ev[:matched_keyword])},
          #{sql_escape(now)},
          0
        ) RETURNING *;
      SQL
      row
    end

    def get_events(limit: 100, since_id: nil, event_type: nil, store_type: nil, french_only: true, sealed_only: false, anti_scalper: false)
      where = ["language = 'FR'"]
      where << "id > #{since_id.to_i}" if since_id && since_id.to_i > 0
      where << "event_type = #{sql_escape(event_type)}" if event_type && !event_type.empty? && event_type != 'ALL'
      where << "store_type = #{sql_escape(store_type)}" if store_type && !store_type.empty? && store_type != 'ALL'
      where << 'is_sealed = 1' if sealed_only

      rows = query("SELECT * FROM events WHERE #{where.join(' AND ')} ORDER BY id DESC LIMIT #{anti_scalper ? (limit.to_i * 2) : limit.to_i}")
      if anti_scalper
        rows = rows.reject { |e| Classifier.abusive_price?(category: e['category'], price_chf: e['price_chf'], title: e['product_title']) }.first(limit.to_i)
      end
      rows.map do |e|
        ev = Classifier.msrp_evaluation(
          category: e['category'],
          price_chf: e['price_chf'],
          title: e['product_title'],
          language: e['language'] || 'FR'
        )
        e.merge(
          'booster_count' => ev[:booster_count],
          'price_per_booster' => ev[:price_per_booster],
          'msrp_tier' => ev[:tier],
          'msrp_label' => ev[:label],
          'msrp_ref' => ev[:ref]
        )
      end
    end

    def mark_all_events_read
      execute('UPDATE events SET read = 1 WHERE read = 0;')
    end

    def get_products(search: nil, stock: nil, store_id: nil, store_type: nil, category: nil, language: 'FR', set_name: nil, sealed_only: true, anti_scalper: false, followed_only: false, grouped: false, max_price: nil, sort: 'restocked', limit: 250)
      where = ["p.language = 'FR'"]
      if search && !search.strip.empty?
        q = "%#{search.strip.downcase}%"
        where << "(LOWER(p.title) LIKE #{sql_escape(q)} OR LOWER(s.name) LIKE #{sql_escape(q)} OR LOWER(COALESCE(p.set_name, '')) LIKE #{sql_escape(q)})"
      end
      if stock == 'in_stock'
        where << 'p.in_stock = 1'
      elsif stock == 'out_of_stock'
        where << 'p.in_stock = 0'
      elsif stock == 'preorder'
        where << 'p.is_preorder = 1'
      end
      where << "p.store_id = #{sql_escape(store_id)}" if store_id && !store_id.empty? && store_id != 'ALL'
      where << "s.store_type = #{sql_escape(store_type)}" if store_type && !store_type.empty? && store_type != 'ALL'
      where << "p.category = #{sql_escape(category)}" if category && !category.empty? && category != 'ALL'
      if set_name && !set_name.empty? && set_name != 'ALL'
        if set_name == 'BLOCK_ME'
          where << "p.set_name LIKE 'ME%'"
        elsif set_name == 'BLOCK_EV'
          where << "p.set_name LIKE 'EV%'"
        elsif set_name == 'BLOCK_ME_EV'
          where << "(p.set_name LIKE 'ME%' OR p.set_name LIKE 'EV%')"
        else
          where << "p.set_name = #{sql_escape(set_name)}"
        end
      end
      where << 'p.is_sealed = 1' if sealed_only
      where << 'p.id IN (SELECT product_id FROM followed_products)' if followed_only
      if max_price && max_price.to_f > 0
        where << "p.price_chf IS NOT NULL AND p.price_chf <= #{max_price.to_f}"
      end

      set_rank_cases = PokeAlert::Classifier::POKEMON_SETS.each_with_index.map do |s, idx|
        "WHEN #{sql_escape(s[:name])} THEN #{idx}"
      end.join(' ')
      set_rank_sql = "CASE p.set_name #{set_rank_cases} ELSE 999 END"

      order_sql = case sort
                  when 'price_asc' then 'CASE WHEN p.price_chf IS NULL THEN 1 ELSE 0 END, p.price_chf ASC'
                  when 'price_desc' then 'CASE WHEN p.price_chf IS NULL THEN 1 ELSE 0 END, p.price_chf DESC'
                  when 'newest' then 'p.first_seen_at DESC'
                  when 'set' then "#{set_rank_sql} ASC, p.in_stock DESC, CASE WHEN p.price_chf IS NULL THEN 1 ELSE 0 END, p.price_chf ASC"
                  else 'p.in_stock DESC, COALESCE(p.last_restocked_at, p.first_seen_at) DESC'
                  end

      fetch_limit = (grouped || anti_scalper) ? [limit.to_i * 4, 1200].min : limit.to_i
      rows = query(<<~SQL)
        SELECT p.*, s.name AS store_name, s.store_type, s.canton,
               CASE WHEN f.product_id IS NOT NULL THEN 1 ELSE 0 END AS is_followed
        FROM products p
        JOIN stores s ON s.id = p.store_id
        LEFT JOIN followed_products f ON f.product_id = p.id
        WHERE #{where.join(' AND ')}
        ORDER BY #{order_sql}
        LIMIT #{fetch_limit}
      SQL
      if anti_scalper
        rows = rows.reject { |p| Classifier.abusive_price?(category: p['category'], price_chf: p['price_chf'], title: p['title']) }
      end
      enriched = rows.map { |r| Classifier.enrich_product(r).merge('is_followed' => r['is_followed'].to_i == 1) }

      return enriched.first(limit.to_i) unless grouped

      grouped_items = group_products_canonically(enriched, sort: sort)

      # Include official greyed-out reference checklist items for ME & EV series when showing unavailable items
      include_refs = sealed_only &&
                     !followed_only &&
                     stock != 'in_stock' &&
                     stock != 'preorder' &&
                     (store_id.nil? || store_id.empty? || store_id == 'ALL') &&
                     (store_type.nil? || store_type.empty? || store_type == 'ALL') &&
                     (max_price.nil? || max_price.to_f <= 0)

      if include_refs
        existing_keys = {}
        grouped_items.each { |p| existing_keys[p['canonical_key']] = true }

        refs = SeriesCatalog.filter_items(set_name: set_name, category: category, search: search)
        refs.each do |ref|
          next if existing_keys[ref['canonical_key']]
          grouped_items << ref.dup
        end

        grouped_items = sort_grouped_products(grouped_items, sort: sort)
      end

      grouped_items.first(limit.to_i)
    end

    def sort_grouped_products(grouped, sort: 'restocked')
      set_rank_map = {}
      PokeAlert::Classifier::POKEMON_SETS.each_with_index { |s, idx| set_rank_map[s[:name]] = idx }
      cat_rank = { 'ETB' => 0, 'Display' => 1, 'Bundle' => 2, 'Coffret' => 3, 'Tin' => 4, 'Booster' => 5, 'Deck' => 6, 'Autre' => 7 }

      grouped.sort_by do |p|
        price_val = (p['price_chf'] && p['price_chf'].to_f > 0) ? p['price_chf'].to_f : 99_999.0
        placeholder_rank = p['is_placeholder'] ? 1 : 0
        stock_rank = p['in_stock'].to_i == 1 ? 0 : 1
        case sort
        when 'price_asc'
          [stock_rank, placeholder_rank, p['price_chf'] ? 0 : 1, price_val]
        when 'price_desc'
          [stock_rank, placeholder_rank, p['price_chf'] ? 0 : 1, -price_val]
        when 'newest'
          [stock_rank, placeholder_rank, -(Time.parse(p['newest_seen'].to_s).to_i rescue 0)]
        when 'set'
          [set_rank_map[p['set_name']] || 999, stock_rank, placeholder_rank, cat_rank[p['category']] || 9, price_val]
        else
          [stock_rank, placeholder_rank, -p['stores_in_stock'].to_i, set_rank_map[p['set_name']] || 999, price_val]
        end
      end
    end

    def group_products_canonically(items, sort: 'restocked')
      buckets = {}
      items.each do |item|
        key = item['canonical_key'] || item['id']
        buckets[key] ||= []
        buckets[key] << item
      end

      grouped = buckets.values.map do |list|
        # Best representative: in-stock first, then lowest valid price CHF
        sorted = list.sort_by do |p|
          [
            p['in_stock'].to_i == 1 ? 0 : 1,
            (p['price_chf'] && p['price_chf'].to_f > 0) ? 0 : 1,
            (p['price_chf'] && p['price_chf'].to_f > 0) ? p['price_chf'].to_f : 99_999.0
          ]
        end
        best = sorted.first.dup
        best_img = sorted.map { |p| p['image_url'] }.find { |u| u && !u.to_s.strip.empty? }
        best['image_url'] = best_img if best_img
        best['title'] = best['canonical_title'] if best['canonical_title'] && !best['canonical_title'].empty?
        best['is_followed'] = list.any? { |p| p['is_followed'] }
        best['is_grouped'] = true
        best['is_placeholder'] = false
        best['offers_count'] = list.length

        # Deduplicate per store keeping the cheapest offer per store
        per_store = {}
        sorted.each do |p|
          per_store[p['store_id']] ||= p
        end
        store_list = per_store.values
        best['stores_total'] = store_list.length
        best['stores_in_stock'] = store_list.count { |p| p['in_stock'].to_i == 1 }
        best['store_offers'] = store_list.first(4).map do |p|
          {
            'store_name' => p['store_name'],
            'price_chf' => p['price_chf'],
            'in_stock' => p['in_stock'],
            'url' => p['url']
          }
        end
        best['latest_activity'] = list.map { |p| p['last_restocked_at'] || p['first_seen_at'] || '' }.max
        best['newest_seen'] = list.map { |p| p['first_seen_at'] || '' }.max
        best
      end

      sort_grouped_products(grouped, sort: sort)
    end

    def compare_product(product_id, include_other_languages: false)
      target = query_one(<<~SQL)
        SELECT p.*, s.name AS store_name, s.store_type, s.canton
        FROM products p
        JOIN stores s ON s.id = p.store_id
        WHERE p.id = #{sql_escape(product_id)}
      SQL
      return nil unless target

      target = Classifier.enrich_product(target)
      t_cat = target['category']
      t_set = target['set_name']
      t_lang = target['language']
      t_sealed = target['is_sealed'].to_i
      t_bcount = target['booster_count']
      t_norm = Classifier.normalize(target['title'])
      t_is_case = t_norm.match?(/\b(case|carton|master\s*case|display\s*de\s*\d+\s*etb)\b/) ? true : false
      t_is_upc = t_norm.match?(/\b(ultra[- ]?premium|super[- ]?premium|upc|spc)\b/) ? true : false
      t_is_pc = t_norm.match?(/\bpokemon\s*center\b/) ? true : false
      t_tokens = Classifier.distinctive_tokens(target['title'], t_set)

      where = [
        "p.category = #{sql_escape(t_cat)}",
        "p.is_sealed = #{t_sealed}",
        "p.language = 'FR'"
      ]
      where << "p.set_name = #{sql_escape(t_set)}" if t_set && !t_set.empty?

      candidates = query(<<~SQL)
        SELECT p.*, s.name AS store_name, s.store_type, s.canton
        FROM products p
        JOIN stores s ON s.id = p.store_id
        WHERE #{where.join(' AND ')}
      SQL

      matched = []
      candidates.each do |c|
        c = Classifier.enrich_product(c)
        if c['id'] == target['id']
          matched << c.merge('is_current' => true, 'match_score' => 100)
          next
        end

        # Fast exact canonical match (unifies "Elite Trainer Box" + "Coffret Dresseur d'Élite" + "ETB")
        if target['canonical_key'] && !target['canonical_key'].start_with?('unique|') && c['canonical_key'] == target['canonical_key']
          matched << c.merge('is_current' => false, 'match_score' => 98)
          next
        end

        c_norm = Classifier.normalize(c['title'])
        c_is_case = c_norm.match?(/\b(case|carton|master\s*case|display\s*de\s*\d+\s*etb)\b/) ? true : false
        next if c_is_case != t_is_case

        c_is_upc = c_norm.match?(/\b(ultra[- ]?premium|super[- ]?premium|upc|spc)\b/) ? true : false
        next if t_cat == 'Coffret' && (c_is_upc != t_is_upc)

        c_is_pc = c_norm.match?(/\bpokemon\s*center\b/) ? true : false
        next if c_is_pc != t_is_pc

        # Keep booster counts aligned (e.g. don't compare 18-booster demi-display with 36-booster display, or tripack with single booster)
        if t_bcount && c['booster_count'] && t_bcount != c['booster_count']
          next
        end

        c_tokens = Classifier.distinctive_tokens(c['title'], t_set)
        overlap = (t_tokens & c_tokens).length
        union = (t_tokens | c_tokens).length
        jaccard = union > 0 ? (overlap.to_f / union) : 0.0

        score = 0
        if t_set && !t_set.empty?
          if %w[ETB Display Bundle].include?(t_cat)
            score = 80 + (jaccard * 20).round
          elsif t_cat == 'Coffret' && t_is_upc
            score = 85 + (jaccard * 15).round
          else
            # For Coffret, Tin, Booster, Deck: require meaningful token overlap if target has distinctive tokens
            if t_tokens.empty?
              score = 70
            elsif overlap >= 1 && (jaccard >= 0.25 || overlap >= 2)
              score = 65 + (jaccard * 35).round
            end
          end
        else
          # No set_name: require strong title token overlap
          if overlap >= 2 && jaccard >= 0.40
            score = (jaccard * 100).round
          end
        end

        next if score < 40
        matched << c.merge('is_current' => false, 'match_score' => score)
      end

      # Sort: in-stock first, then lowest price CHF, then match score
      matched.sort_by! do |m|
        [
          m['in_stock'].to_i == 1 ? 0 : 1,
          m['price_chf'] ? 0 : 1,
          m['price_chf'] ? m['price_chf'].to_f : 99_999.0,
          -m['match_score'].to_i
        ]
      end

      in_stock_priced = matched.select { |m| m['in_stock'].to_i == 1 && m['price_chf'] && m['price_chf'].to_f > 0 }
      best_price = in_stock_priced.map { |m| m['price_chf'].to_f }.min
      worst_price = in_stock_priced.map { |m| m['price_chf'].to_f }.max
      savings = (best_price && worst_price && worst_price > best_price) ? (worst_price - best_price).round(2) : 0.0

      followed_map = followed_product_ids_map
      matched.each do |m|
        m['is_followed'] = followed_map.key?(m['id'])
        if best_price && m['in_stock'].to_i == 1 && m['price_chf']
          diff = (m['price_chf'].to_f - best_price).round(2)
          m['diff_from_best'] = diff
          m['is_best_price'] = (diff <= 0.01)
        else
          m['diff_from_best'] = nil
          m['is_best_price'] = false
        end
      end

      {
        target: target,
        matches: matched,
        summary: {
          stores_count: matched.map { |m| m['store_id'] }.uniq.length,
          offers_count: matched.length,
          in_stock_count: matched.count { |m| m['in_stock'].to_i == 1 },
          best_in_stock_price: best_price,
          worst_in_stock_price: worst_price,
          savings_chf: savings
        }
      }
    end

    def get_watchlist
      query('SELECT * FROM watchlist ORDER BY id DESC')
    end

    def add_watchlist_item(keyword:, max_price_chf: nil, category: 'ALL')
      now = Time.now.utc.iso8601
      query_one(<<~SQL)
        INSERT INTO watchlist (keyword, max_price_chf, category, notify_priority, created_at)
        VALUES (#{sql_escape(keyword.strip)}, #{sql_escape(max_price_chf)}, #{sql_escape(category || 'ALL')}, 1, #{sql_escape(now)})
        RETURNING *;
      SQL
    end

    def delete_watchlist_item(id)
      execute("DELETE FROM watchlist WHERE id = #{id.to_i};")
    end

    # --- FOLLOWED PRODUCTS ("Suivre ce produit") ---
    def follow_product(product_id, target_price_chf: nil)
      prod = query_one(<<~SQL)
        SELECT p.*, s.name AS store_name
        FROM products p
        JOIN stores s ON s.id = p.store_id
        WHERE p.id = #{sql_escape(product_id)}
      SQL
      return nil unless prod

      now = Time.now.utc.iso8601
      execute(<<~SQL)
        INSERT OR REPLACE INTO followed_products (
          product_id, title, store_id, store_name, url, target_price_chf, created_at
        ) VALUES (
          #{sql_escape(prod['id'])},
          #{sql_escape(prod['title'])},
          #{sql_escape(prod['store_id'])},
          #{sql_escape(prod['store_name'])},
          #{sql_escape(prod['url'])},
          #{sql_escape(target_price_chf)},
          #{sql_escape(now)}
        );
      SQL
      get_followed_products.find { |f| f['product_id'] == prod['id'] }
    end

    def unfollow_product(product_id)
      execute("DELETE FROM followed_products WHERE product_id = #{sql_escape(product_id)};")
    end

    def followed_product_ids_map
      rows = query('SELECT product_id, target_price_chf FROM followed_products')
      map = {}
      rows.each { |r| map[r['product_id']] = r }
      map
    end

    def get_followed_products
      rows = query(<<~SQL)
        SELECT f.product_id, f.target_price_chf, f.created_at AS followed_at,
               COALESCE(p.title, f.title) AS title,
               COALESCE(p.url, f.url) AS url,
               COALESCE(s.name, f.store_name) AS store_name,
               s.canton,
               p.image_url,
               p.price_chf,
               p.in_stock,
               p.is_preorder,
               p.category,
               p.language,
               p.set_name
        FROM followed_products f
        LEFT JOIN products p ON p.id = f.product_id
        LEFT JOIN stores s ON s.id = COALESCE(p.store_id, f.store_id)
        ORDER BY COALESCE(p.in_stock, 0) DESC, f.created_at DESC
      SQL
      rows.map { |r| Classifier.enrich_product(r).merge('is_followed' => true) }
    end

    # --- FRENCH RELEASE CALENDAR ENRICHED WITH LIVE SWISS STOCK ---
    def get_calendar_releases
      today = Date.today
      wl_keywords = get_watchlist.map { |w| Classifier.normalize(w['keyword']) }

      FRENCH_RELEASES.map do |rel|
        rel_date = Date.parse(rel[:release_date])
        days_until = (rel_date - today).to_i

        # Match live FR sealed products in Swiss stores
        stats = if rel[:set_name] && (!rel[:search_query] || rel[:search_query].empty?)
                  query_one(<<~SQL)
                    SELECT COUNT(*) AS total_cnt,
                           SUM(CASE WHEN in_stock = 1 THEN 1 ELSE 0 END) AS stock_cnt,
                           SUM(CASE WHEN is_preorder = 1 THEN 1 ELSE 0 END) AS pre_cnt,
                           MIN(CASE WHEN in_stock = 1 AND price_chf > 0 THEN price_chf END) AS min_price
                    FROM products
                    WHERE language = 'FR' AND is_sealed = 1 AND set_name = #{sql_escape(rel[:set_name])}
                  SQL
                else
                  q = "%#{(rel[:search_query] || rel[:watch_keyword]).downcase}%"
                  query_one(<<~SQL)
                    SELECT COUNT(*) AS total_cnt,
                           SUM(CASE WHEN in_stock = 1 THEN 1 ELSE 0 END) AS stock_cnt,
                           SUM(CASE WHEN is_preorder = 1 THEN 1 ELSE 0 END) AS pre_cnt,
                           MIN(CASE WHEN in_stock = 1 AND price_chf > 0 THEN price_chf END) AS min_price
                    FROM products
                    WHERE language = 'FR' AND is_sealed = 1 AND LOWER(title) LIKE #{sql_escape(q)}
                  SQL
                end

        kw_norm = Classifier.normalize(rel[:watch_keyword])
        is_watched = wl_keywords.any? { |k| k == kw_norm }

        rel.merge(
          days_until: days_until,
          is_upcoming: days_until >= 0,
          is_watched: is_watched,
          swiss_total: (stats && stats['total_cnt'] || 0).to_i,
          swiss_in_stock: (stats && stats['stock_cnt'] || 0).to_i,
          swiss_preorders: (stats && stats['pre_cnt'] || 0).to_i,
          min_price_chf: stats ? stats['min_price'] : nil
        )
      end
    end

    def get_stats
      since_24h = (Time.now.utc - 86_400).iso8601
      prod = query_one(<<~SQL)
        SELECT
          COUNT(*) AS total_products,
          SUM(CASE WHEN is_sealed = 1 AND language = 'FR' THEN 1 ELSE 0 END) AS fr_sealed_total,
          SUM(CASE WHEN in_stock = 1 AND is_sealed = 1 AND language = 'FR' THEN 1 ELSE 0 END) AS fr_sealed_in_stock,
          SUM(CASE WHEN in_stock = 1 THEN 1 ELSE 0 END) AS total_in_stock
        FROM products
      SQL
      ev = query_one(<<~SQL)
        SELECT
          COUNT(*) AS events_24h,
          SUM(CASE WHEN event_type = 'RESTOCK' THEN 1 ELSE 0 END) AS restocks_24h,
          SUM(CASE WHEN event_type = 'NEW_PRODUCT' THEN 1 ELSE 0 END) AS new_products_24h,
          SUM(CASE WHEN read = 0 THEN 1 ELSE 0 END) AS unread_events
        FROM events
        WHERE created_at >= #{sql_escape(since_24h)}
      SQL
      st = query_one(<<~SQL)
        SELECT
          COUNT(*) AS total_stores,
          SUM(CASE WHEN enabled = 1 THEN 1 ELSE 0 END) AS enabled_stores,
          SUM(CASE WHEN enabled = 1 AND store_type = 'independant' THEN 1 ELSE 0 END) AS indep_stores,
          SUM(CASE WHEN enabled = 1 AND store_type = 'grande_enseigne' THEN 1 ELSE 0 END) AS major_stores,
          SUM(CASE WHEN status = 'ok' THEN 1 ELSE 0 END) AS healthy_stores
        FROM stores
      SQL
      fol = query_one('SELECT COUNT(*) AS cnt FROM followed_products')
      {
        total_products: (prod['total_products'] || 0).to_i,
        fr_sealed_total: (prod['fr_sealed_total'] || 0).to_i,
        fr_sealed_in_stock: (prod['fr_sealed_in_stock'] || 0).to_i,
        total_in_stock: (prod['total_in_stock'] || 0).to_i,
        followed_count: (fol && fol['cnt'] || 0).to_i,
        events_24h: (ev['events_24h'] || 0).to_i,
        restocks_24h: (ev['restocks_24h'] || 0).to_i,
        new_products_24h: (ev['new_products_24h'] || 0).to_i,
        unread_events: (ev['unread_events'] || 0).to_i,
        total_stores: (st['total_stores'] || 0).to_i,
        enabled_stores: (st['enabled_stores'] || 0).to_i,
        indep_stores: (st['indep_stores'] || 0).to_i,
        major_stores: (st['major_stores'] || 0).to_i,
        healthy_stores: (st['healthy_stores'] || 0).to_i
      }
    end
  end
end
