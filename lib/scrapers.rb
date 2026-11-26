# frozen_string_literal: true

require 'json'
require 'uri'
require 'cgi'
require 'digest'
require 'thread'
require_relative 'fetcher'
require_relative 'classifier'

module PokeAlert
  module Scrapers
    SHOPIFY_THROTTLE_MUTEX = Mutex.new
    @last_shopify_req_at = 0.0
    @shopify_store_backoff = {}

    module_function

    def shopify_polite_wait(store_id = nil)
      return true if ENV['POKEALERT_TEST'] == '1'

      SHOPIFY_THROTTLE_MUTEX.synchronize do
        now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        if store_id && @shopify_store_backoff[store_id] && now < @shopify_store_backoff[store_id]
          return false
        end

        wait_s = 1.6 - (now - @last_shopify_req_at)
        sleep(wait_s) if wait_s > 0
        @last_shopify_req_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        true
      end
    end

    def record_shopify_rate_limit(store_id, seconds = 120)
      SHOPIFY_THROTTLE_MUTEX.synchronize do
        @shopify_store_backoff[store_id] = Process.clock_gettime(Process::CLOCK_MONOTONIC) + seconds
      end
    end

    def scrape_store(store)
      detected = store['detected_adapter'].to_s.strip
      configured = store['adapter'].to_s.strip
      adapter = !detected.empty? ? detected : (configured.empty? ? 'auto' : configured)

      case adapter
      when 'shopify'
        # NEVER silently downgrade a confirmed Shopify store to HTML on transient 429/timeout!
        scrape_shopify(store)
      when 'woocommerce'
        # NEVER silently downgrade a confirmed WooCommerce store to HTML on transient timeout!
        scrape_woocommerce(store)
      when 'html'
        scrape_html(store)
      else
        scrape_auto(store)
      end
    end

    def scrape_auto(store)
      s_res = scrape_shopify(store)
      return s_res if s_res[:ok]

      w_res = scrape_woocommerce(store)
      return w_res if w_res[:ok]

      h_res = scrape_html(store)
      return h_res if h_res[:ok]

      return h_res if h_res[:blocked]
      return s_res if s_res[:blocked]
      h_res
    end

    def normalize_base_url(url)
      u = url.to_s.strip.sub(%r{/+\z}, '')
      u = "https://#{u}" unless u.start_with?('http://', 'https://')
      uri = URI.parse(u)
      "#{uri.scheme}://#{uri.host}#{uri.port && ![80, 443].include?(uri.port) ? ":#{uri.port}" : ''}"
    rescue URI::InvalidURIError
      url.to_s.strip.sub(%r{/+\z}, '')
    end

    # ==========================================================
    # 1. SHOPIFY ADAPTER (/products.json)
    # ==========================================================
    def scrape_shopify(store)
      base_url = normalize_base_url(store['url'])
      scan_url = (store['scan_url'] && !store['scan_url'].empty?) ? store['scan_url'].sub(%r{/+\z}, '') : base_url
      endpoint_base = scan_url.include?('/collections/') ? "#{scan_url}/products.json" : "#{base_url}/products.json"

      all_raw = []
      last_resp = nil
      complete_catalog = false
      hit_rate_limit = false

      unless shopify_polite_wait(store['id'])
        return {
          ok: false,
          adapter: 'shopify',
          blocked: true,
          products: [],
          message: 'Pause anti-saturation Shopify (2 min) — nouvel essai automatique'
        }
      end

      url = "#{endpoint_base}?limit=250&page=1"
      resp = Fetcher.get(url, timeout: 14, accept: 'application/json')
      last_resp = resp
      if resp[:ok]
        parsed = safe_json(resp[:body])
        if parsed.is_a?(Hash) && parsed['products'].is_a?(Array)
          all_raw = parsed['products']
          complete_catalog = all_raw.length < 250
        end
      elsif resp[:code] == 429
        hit_rate_limit = true
        record_shopify_rate_limit(store['id'], 120)
      elsif endpoint_base != "#{base_url}/products.json" && resp[:code] == 404
        # Fallback: if a collection URL failed with 404, try root /products.json once
        if shopify_polite_wait(store['id'])
          resp2 = Fetcher.get("#{base_url}/products.json?limit=250&page=1", timeout: 14, accept: 'application/json')
          last_resp = resp2
          if resp2[:ok] && (parsed = safe_json(resp2[:body])).is_a?(Hash) && parsed['products'].is_a?(Array)
            all_raw = parsed['products']
            complete_catalog = all_raw.length < 250
          elsif resp2[:code] == 429
            hit_rate_limit = true
            record_shopify_rate_limit(store['id'], 120)
          end
        end
      end

      if all_raw.empty?
        return {
          ok: false,
          adapter: 'shopify',
          blocked: last_resp ? last_resp[:blocked] : false,
          products: [],
          message: hit_rate_limit ? 'Limite temporaire Shopify (HTTP 429) — pause 2 min' : ((last_resp && last_resp[:error]) || 'Pas de flux Shopify /products.json')
        }
      end

      default_fr = store['default_french'].to_i == 1
      products = []
      all_raw.each do |item|
        title = item['title'].to_s.strip
        next if title.empty?

        tags = item['tags'].is_a?(Array) ? item['tags'].join(' ') : item['tags'].to_s
        ptype = item['product_type'].to_s
        next unless Classifier.pokemon_tcg?(title, tags, ptype)

        variants = item['variants'].is_a?(Array) ? item['variants'] : []
        handle = item['handle'].to_s
        product_url = handle.empty? ? base_url : "#{base_url}/products/#{handle}"
        image_url = (item['images'].is_a?(Array) && item['images'].first) ? item['images'].first['src'] : nil

        info = Classifier.classify(
          title: title,
          tags: tags,
          product_type: ptype,
          url: product_url,
          default_french: default_fr
        )

        # Strict variant stock check:
        # 1. Explicit sold-out tag/title override
        norm_tags = Classifier.normalize("#{title} #{tags}")
        explicitly_oos = norm_tags.match?(/\b(sold[- ]?out|rupture\s*de\s*stock|epuise|out[- ]?of[- ]?stock)\b/)

        # 2. If product has multiple language variants (e.g. FR vs EN/DE/IT), strictly match FR variant!
        relevant_variants = variants
        if variants.length > 1
          lang_var_rx = /\b(fr|fra|francais|french|vf|en|eng|anglais|english|de|deu|all|deutsch|allemand|it|ita|italien|italiano|jp|jap|japonais|japanese)\b/
          has_lang_variants = variants.any? { |v| Classifier.normalize(v['title']).match?(lang_var_rx) }
          if has_lang_variants
            fr_vars = variants.select { |v| Classifier.normalize(v['title']).match?(/\b(fr|fra|francais|french|vf)\b/) }
            if fr_vars.empty?
              info[:language] = 'NON_FR'
            else
              info[:language] = 'FR'
              relevant_variants = fr_vars
            end
          end
        end

        avail_variants = explicitly_oos ? [] : relevant_variants.select { |v| v['available'] == true }
        in_stock = !avail_variants.empty?

        chosen_variants = in_stock ? avail_variants : relevant_variants
        prices = chosen_variants.map { |v| parse_price(v['price']) }.compact
        price_chf = prices.min
        compare_prices = chosen_variants.map { |v| parse_price(v['compare_at_price']) }.compact
        compare_at = compare_prices.max

        ext_id = item['id'].to_s
        products << {
          id: make_product_id(store['id'], ext_id),
          store_id: store['id'],
          external_id: ext_id,
          title: title,
          url: product_url,
          image_url: image_url,
          price_chf: price_chf,
          compare_at_price: (compare_at && price_chf && compare_at > price_chf) ? compare_at : nil,
          in_stock: in_stock ? 1 : 0,
          is_preorder: info[:is_preorder] ? 1 : 0,
          category: info[:category],
          language: info[:language],
          is_sealed: info[:is_sealed] ? 1 : 0,
          set_name: info[:set_name]
        }
      end

      {
        ok: true,
        adapter: 'shopify',
        blocked: false,
        complete_catalog: complete_catalog,
        products: products,
        message: "Shopify OK (#{products.length} produits Pokémon)"
      }
    end

    # ==========================================================
    # 2. WOOCOMMERCE STORE API ADAPTER (/wp-json/wc/store/v1/products)
    # ==========================================================
    def scrape_woocommerce(store)
      base_url = normalize_base_url(store['url'])
      endpoints = [
        "#{base_url}/wp-json/wc/store/v1/products?per_page=100&search=pokemon",
        "#{base_url}/wp-json/wc/store/v1/products?per_page=100&orderby=date&order=desc"
      ]

      seen_ids = {}
      all_raw = []
      last_resp = nil
      api_confirmed = false

      endpoints.each do |url|
        resp = Fetcher.get(url, timeout: 14, accept: 'application/json')
        last_resp = resp
        next unless resp[:ok]

        parsed = safe_json(resp[:body])
        next unless parsed.is_a?(Array)

        api_confirmed = true
        parsed.each do |item|
          next unless item.is_a?(Hash) && item['id']
          next if seen_ids[item['id']]

          seen_ids[item['id']] = true
          all_raw << item
        end
        break if all_raw.length >= 100
      end

      unless api_confirmed
        return {
          ok: false,
          adapter: 'woocommerce',
          blocked: last_resp ? last_resp[:blocked] : false,
          products: [],
          message: (last_resp && last_resp[:error]) || 'Pas d’API WooCommerce Store'
        }
      end

      default_fr = store['default_french'].to_i == 1
      products = []
      all_raw.each do |item|
        title = decode_html(item['name'].to_s).strip
        next if title.empty?

        cats = (item['categories'].is_a?(Array) ? item['categories'].map { |c| c['name'] }.join(' ') : '')
        tags = (item['tags'].is_a?(Array) ? item['tags'].map { |t| t['name'] }.join(' ') : '')
        next unless Classifier.pokemon_tcg?(title, tags, cats)

        prices_obj = item['prices'].is_a?(Hash) ? item['prices'] : {}
        minor = (prices_obj['currency_minor_unit'] || 2).to_i
        divisor = 10.0**minor
        price_chf = prices_obj['price'] ? (prices_obj['price'].to_f / divisor).round(2) : nil
        price_chf = nil if price_chf && price_chf <= 0
        regular = prices_obj['regular_price'] ? (prices_obj['regular_price'].to_f / divisor).round(2) : nil
        compare_at = (regular && price_chf && regular > price_chf) ? regular : nil

        product_url = item['permalink'].to_s
        product_url = base_url if product_url.empty?
        image_url = (item['images'].is_a?(Array) && item['images'].first) ? item['images'].first['src'] : nil

        info = Classifier.classify(
          title: title,
          tags: tags,
          product_type: cats,
          url: product_url,
          default_french: default_fr
        )

        # Strict WooCommerce stock verification:
        in_stock = woo_item_truly_in_stock?(item, info[:is_preorder])

        ext_id = item['id'].to_s
        products << {
          id: make_product_id(store['id'], ext_id),
          store_id: store['id'],
          external_id: ext_id,
          title: title,
          url: product_url,
          image_url: image_url,
          price_chf: price_chf,
          compare_at_price: compare_at,
          in_stock: in_stock ? 1 : 0,
          is_preorder: info[:is_preorder] ? 1 : 0,
          category: info[:category],
          language: info[:language],
          is_sealed: info[:is_sealed] ? 1 : 0,
          set_name: info[:set_name]
        }
      end

      {
        ok: true,
        adapter: 'woocommerce',
        blocked: false,
        complete_catalog: true,
        products: products,
        message: "WooCommerce OK (#{products.length} produits Pokémon)"
      }
    end

    def woo_item_truly_in_stock?(item, is_preorder)
      return false unless item['is_in_stock'] == true
      return false if item['is_purchasable'] == false
      return false if item['is_on_backorder'] == true && !is_preorder

      # Check stock_availability object
      avail = item['stock_availability'].is_a?(Hash) ? item['stock_availability'] : {}
      avail_cls = avail['class'].to_s.downcase
      avail_txt = Classifier.normalize(strip_tags(avail['text'].to_s))
      return false if avail_cls.include?('out-of-stock') || avail_cls.include?('unavailable')
      return false if avail_txt.match?(/\b(rupture|epuise|indisponible|hors\s*stock|out\s*of\s*stock|sold\s*out|ausverkauft|nicht\s*verfugbar)\b/)

      # Check add_to_cart button metadata
      atc = item['add_to_cart'].is_a?(Hash) ? item['add_to_cart'] : {}
      atc_txt = Classifier.normalize(atc['text'].to_s)
      return false if atc_txt.match?(/\b(lire\s+la\s+suite|read\s+more|rupture|epuise|indisponible|out\s*of\s*stock)\b/)
      return false if atc.key?('maximum') && !atc['maximum'].nil? && atc['maximum'].to_i <= 0

      true
    end

    # ==========================================================
    # 3. HTML / JSON-LD / NEXT_DATA ADAPTER (With Real Product-Page Stock Verification)
    # ==========================================================
    def scrape_html(store)
      target_url = (store['scan_url'] && !store['scan_url'].empty?) ? store['scan_url'] : store['url']
      base_url = normalize_base_url(store['url'])
      resp = Fetcher.get(target_url, timeout: 16, accept: 'text/html,application/xhtml+xml,*/*;q=0.8')

      unless resp[:ok]
        return {
          ok: false,
          adapter: 'html',
          blocked: resp[:blocked],
          products: [],
          message: resp[:error] || 'Impossible de charger la page'
        }
      end

      html = resp[:body].to_s.encode('UTF-8', invalid: :replace, undef: :replace, replace: '')
      default_fr = store['default_french'].to_i == 1

      raw_items = []
      raw_items.concat(extract_json_ld_products(html, base_url))
      raw_items.concat(extract_next_data_products(html, base_url)) if raw_items.empty?
      raw_items.concat(extract_html_cards(html, base_url, target_url)) if raw_items.empty?

      # Filter to unique Pokémon items first
      seen = {}
      candidates = []
      is_single_page = (raw_items.length == 1 && target_url != base_url)

      raw_items.each do |item|
        title = decode_html(item[:title].to_s).gsub(/\s+/, ' ').strip
        next if title.length < 4

        url = absolutize_url(item[:url], base_url, target_url)
        key = "#{url.downcase}|#{title.downcase}"
        next if seen[key]
        seen[key] = true

        next unless is_single_page || Classifier.pokemon_tcg?(title, '', '')

        candidates << item.merge(title: title, url: url)
      end

      # Verify real stock on each candidate's product page when listing page did not provide authoritative schema availability
      to_verify = candidates.select { |c| c[:needs_page_verify] && c[:url] != target_url && c[:url].start_with?('http') }.first(20)
      verify_candidates_in_parallel(to_verify, base_url) unless to_verify.empty?

      products = []
      candidates.each do |item|
        next if item[:language_override] == 'NON_FR'

        info = Classifier.classify(
          title: item[:title],
          tags: '',
          product_type: '',
          url: item[:url],
          default_french: default_fr
        )
        info[:language] = 'FR' if item[:language_override] == 'FR'
        is_preorder = info[:is_preorder] || (item[:is_preorder] == true)

        ext_id = Digest::SHA1.hexdigest(item[:url])[0, 16]
        products << {
          id: make_product_id(store['id'], ext_id),
          store_id: store['id'],
          external_id: ext_id,
          title: item[:title],
          url: item[:url],
          image_url: item[:image_url] ? absolutize_url(item[:image_url], base_url, target_url) : nil,
          price_chf: item[:price_chf],
          compare_at_price: nil,
          in_stock: item[:in_stock] ? 1 : 0,
          is_preorder: is_preorder ? 1 : 0,
          category: info[:category],
          language: info[:language],
          is_sealed: info[:is_sealed] ? 1 : 0,
          set_name: info[:set_name]
        }
      end

      {
        ok: true,
        adapter: 'html',
        blocked: false,
        complete_catalog: false,
        products: products,
        message: products.empty? ? 'Page chargée (0 produit Pokémon détecté)' : "Web vérifié OK (#{products.length} produits Pokémon)"
      }
    end

    def verify_candidates_in_parallel(items, base_url)
      queue = Queue.new
      items.each { |it| queue << it }

      worker_count = [6, items.length].min
      workers = Array.new(worker_count) do
        Thread.new do
          loop do
            item = begin
                     queue.pop(true)
                   rescue ThreadError
                     nil
                   end
            break unless item

            begin
              verify_single_product_page(item, base_url)
            rescue StandardError
              item[:in_stock] = false
            end
          end
        end
      end
      workers.each(&:join)
    end

    def verify_single_product_page(item, base_url)
      resp = Fetcher.get(item[:url], timeout: 6, accept: 'text/html,application/xhtml+xml,*/*;q=0.8')
      unless resp[:ok]
        # Never assume in stock when product page cannot be verified
        item[:in_stock] = false
        return
      end

      html = resp[:body].to_s.encode('UTF-8', invalid: :replace, undef: :replace, replace: '')
      parsed = extract_page_stock_status(html, base_url)
      item[:in_stock] = parsed[:in_stock]
      item[:is_preorder] = true if parsed[:is_preorder]
      item[:language_override] = parsed[:language_override] if parsed[:language_override]
      # ALWAYS prefer the verified product-page price over a potentially wrong/foreign listing-card price!
      item[:price_chf] = parsed[:price_chf] if parsed[:price_chf] && parsed[:price_chf] > 0
      item[:image_url] = parsed[:image_url] if parsed[:image_url] && (item[:image_url].nil? || item[:image_url].empty?)
      # Expand truncated listing titles (e.g. "Coffret Dresseur d'Elite...")
      if item[:title].to_s.match?(/(\.\.\.|…)\z/) && parsed[:full_title] && parsed[:full_title].length > item[:title].length
        item[:title] = parsed[:full_title]
      end
    end

    def extract_prestashop_french_combination(html)
      m = html.match(/var\s+combinations\s*=\s*(\{.*?\});/m)
      return nil unless m

      combos = safe_json(m[1])
      return nil unless combos.is_a?(Hash) && !combos.empty?

      lang_rx = /\b(francais|french|anglais|english|allemand|deutsch|german|italien|italiano|italian|japonais|japanese|espagnol|spanish|coreen|korean|chinois|chinese)\b/
      has_lang_group = combos.values.any? do |c|
        vals = c['attributes_values'].is_a?(Hash) ? c['attributes_values'].values : []
        vals.any? { |v| Classifier.normalize(v).match?(lang_rx) }
      end
      return nil unless has_lang_group

      fr_combos = combos.values.select do |c|
        vals = c['attributes_values'].is_a?(Hash) ? c['attributes_values'].values : []
        vals.any? { |v| Classifier.normalize(v).match?(/\b(francais|french|fr)\b/) }
      end

      return { language_override: 'NON_FR', in_stock: false, price_chf: nil } if fr_combos.empty?

      tax = (html[/var\s+taxRate\s*=\s*([\d.]+)/, 1] || '8.1').to_f
      base_incl = html[/var\s+productBasePriceTaxIncl\s*=\s*([\d.]+)/, 1]&.to_f
      if base_incl.nil? || base_incl <= 0
        base_incl = html[/var\s+productPrice\s*=\s*([\d.]+)/, 1]&.to_f || 0.0
      end

      # Pick in-stock FR combo if available, otherwise cheapest FR combo
      avail_fr = fr_combos.select { |c| c['quantity'].to_i > 0 }
      chosen = avail_fr.empty? ? fr_combos.first : avail_fr.min_by { |c| c['price'].to_f }

      price_delta_incl = chosen['price'].to_f * (1.0 + tax / 100.0)
      raw_price = base_incl + price_delta_incl

      # Apply PrestaShop specific_price reduction if present
      sp = chosen['specific_price']
      if sp.is_a?(Hash) && sp['reduction'].to_f > 0
        if sp['reduction_type'].to_s == 'percentage'
          raw_price *= (1.0 - sp['reduction'].to_f)
        elsif sp['reduction_type'].to_s == 'amount'
          red = sp['reduction'].to_f
          red *= (1.0 + tax / 100.0) if sp['reduction_tax'].to_s == '0'
          raw_price -= red
        end
      end

      final_price = raw_price > 0 ? raw_price.round(2) : nil
      {
        language_override: 'FR',
        in_stock: !avail_fr.empty?,
        price_chf: final_price
      }
    end

    def extract_page_stock_status(html, base_url)
      result = { in_stock: false, is_preorder: false, price_chf: nil, image_url: nil, language_override: nil, full_title: nil }

      h1 = html[%r{<h1[^>]*>(.*?)</h1>}mi, 1]
      result[:full_title] = strip_tags(h1) if h1 && strip_tags(h1).length >= 6

      # 0. PrestaShop multi-language combinations (e.g. The Mana Shop: Français vs Italien/Allemand/Anglais!)
      ps = extract_prestashop_french_combination(html)
      if ps
        result[:language_override] = ps[:language_override]
        result[:in_stock] = ps[:in_stock]
        result[:price_chf] = ps[:price_chf] if ps[:price_chf]
        og_img = html[/<meta[^>]+property=["']og:image["'][^>]+content=["']([^"']+)["']/i, 1]
        result[:image_url] = og_img
        return result
      end

      # 1. Extract price/image from OpenGraph / meta first as fallback
      og_price = html[/<meta[^>]+property=["'](?:product:price:amount|og:price:amount)["'][^>]+content=["']([^"']+)["']/i, 1] ||
                 html[/itemprop=["']price["'][^>]+content=["']([^"']+)["']/i, 1]
      result[:price_chf] = parse_price(og_price)
      og_img = html[/<meta[^>]+property=["']og:image["'][^>]+content=["']([^"']+)["']/i, 1]
      result[:image_url] = og_img

      # 2. Authoritative JSON-LD Product availability
      ld_items = extract_json_ld_products(html, base_url)
      if !ld_items.empty?
        first = ld_items.first
        result[:price_chf] = first[:price_chf] if first[:price_chf]
        result[:image_url] = first[:image_url] if first[:image_url]
        unless first[:needs_page_verify]
          result[:in_stock] = first[:in_stock]
          result[:is_preorder] = first[:is_preorder] == true
          return result
        end
      end

      # 3. Microdata schema.org/InStock vs OutOfStock / SoldOut / Discontinued / PreOrder
      schema_matches = html.scan(%r{schema\.org/(InStock|OutOfStock|SoldOut|Discontinued|PreOrder|LimitedAvailability|OnlineOnly)}i).flatten.map(&:downcase).uniq
      unless schema_matches.empty?
        if schema_matches.include?('outofstock') || schema_matches.include?('soldout') || schema_matches.include?('discontinued')
          first_schema = html[%r{schema\.org/(InStock|OutOfStock|SoldOut|Discontinued|PreOrder|LimitedAvailability|OnlineOnly)}i, 1].to_s.downcase
          if %w[outofstock soldout discontinued].include?(first_schema)
            result[:in_stock] = false
            return result
          end
        end
        if schema_matches.include?('preorder')
          result[:in_stock] = true
          result[:is_preorder] = true
          return result
        end
        if schema_matches.include?('instock') || schema_matches.include?('limitedavailability') || schema_matches.include?('onlineonly')
          result[:in_stock] = true
          return result
        end
      end

      # 4. Explicit out-of-stock / disabled-cart DOM markers (PrestaShop, Fnac, WoG, Magento, etc.)
      if html.match?(/product-unavailable|f-buyBox-availabilityStatus-unavailable|add[-_]?to[-_]?cart[^>]{0,80}\bdisabled\b|class=["'][^"']*out[-_]?of[-_]?stock[^"']*["']|actuellement\s+indisponible|indisponible\s+en\s+ligne|en\s+rupture\s+de\s+stock|nicht\s+mehr\s+lieferbar|zurzeit\s+ausverkauft|artikel\s+ist\s+ausverkauft/i)
        result[:in_stock] = false
        return result
      end

      # 5. Require explicit positive buy button signal (linear O(n) scan — zero backtracking!)
      has_active_buy = html.scan(%r{<button\b[^>]*>.*?</button>}mi).any? do |btn|
        next false if btn.match?(/\bdisabled\b/i)
        strip_tags(btn).match?(/\b(ajouter\s+au\s+panier|in\s+den\s+warenkorb|add\s+to\s+cart|pr[eé]commander|jetzt\s+kaufen)\b/i)
      end
      has_active_buy ||= html.match?(/\b(auf\s+lager|sofort\s+lieferbar|en\s+stock\s+en\s+ligne)\b/i)

      result[:in_stock] = has_active_buy ? true : false
      result
    end

    def extract_json_ld_products(html, base_url)
      items = []
      html.scan(%r{<script[^>]*type=["']application/ld\+json["'][^>]*>(.*?)</script>}mi) do |match|
        parsed = safe_json(match[0].strip)
        next unless parsed

        collect_ld_nodes(parsed, items, base_url)
      end
      items
    end

    def collect_ld_nodes(node, items, base_url)
      if node.is_a?(Array)
        node.each { |n| collect_ld_nodes(n, items, base_url) }
        return
      end
      return unless node.is_a?(Hash)

      type = node['@type'].is_a?(Array) ? node['@type'].join(' ') : node['@type'].to_s
      if type.match?(/Product/i) && node['name']
        offers = node['offers']
        offers = offers.first if offers.is_a?(Array)
        offers = {} unless offers.is_a?(Hash)
        avail = offers['availability'].to_s
        has_avail = !avail.empty?
        is_preorder = avail.match?(/PreOrder/i) ? true : false
        in_stock = has_avail ? (avail.match?(/InStock|PreOrder|LimitedAvailability|OnlineOnly/i) ? true : false) : false
        price = parse_price(offers['price'] || offers['lowPrice'])
        img = node['image']
        img = img.first if img.is_a?(Array)
        img = img['url'] if img.is_a?(Hash)

        items << {
          title: node['name'].to_s,
          url: (offers['url'] || node['url'] || base_url).to_s,
          image_url: img.is_a?(String) ? img : nil,
          price_chf: price,
          in_stock: in_stock,
          is_preorder: is_preorder,
          needs_page_verify: !has_avail
        }
      end

      if node['itemListElement'].is_a?(Array)
        node['itemListElement'].each do |el|
          next unless el.is_a?(Hash)
          if el['item'].is_a?(Hash)
            collect_ld_nodes(el['item'], items, base_url)
          else
            collect_ld_nodes(el, items, base_url)
          end
        end
      end

      collect_ld_nodes(node['@graph'], items, base_url) if node['@graph']
      collect_ld_nodes(node['mainEntity'], items, base_url) if node['mainEntity']
    end

    def extract_next_data_products(html, base_url)
      m = html.match(%r{<script[^>]*id=["']__NEXT_DATA__["'][^>]*>(.*?)</script>}mi)
      return [] unless m

      data = safe_json(m[1])
      return [] unless data

      items = []
      walk_next_data(data, items, base_url, 0)
      items
    end

    def walk_next_data(node, items, base_url, depth)
      return if depth > 8 || items.length >= 120

      if node.is_a?(Array)
        node.each { |n| walk_next_data(n, items, base_url, depth + 1) }
      elsif node.is_a?(Hash)
        title = node['name'] || node['title'] || node['productName']
        price = node['price'] || (node['pricing'].is_a?(Hash) ? node['pricing']['price'] : nil)
        url = node['url'] || node['productUrl'] || node['href'] || node['slug']
        if title.is_a?(String) && title.match?(/pok[eé]mon/i) && (price || url)
          has_stock_field = node.key?('inStock') || node.key?('available') || node.key?('availability')
          avail_val = node.key?('inStock') ? node['inStock'] : (node.key?('available') ? node['available'] : node['availability'])
          in_stock = has_stock_field && !(avail_val == false || avail_val.to_s.match?(/out|false|sold|unavail/i))
          items << {
            title: title,
            url: url.is_a?(String) ? url : base_url,
            image_url: node['image'].is_a?(String) ? node['image'] : (node['imageUrl'].is_a?(String) ? node['imageUrl'] : nil),
            price_chf: parse_price(price.is_a?(Hash) ? price['amount'] : price),
            in_stock: in_stock,
            needs_page_verify: !has_stock_field
          }
        end
        node.each_value { |v| walk_next_data(v, items, base_url, depth + 1) if v.is_a?(Hash) || v.is_a?(Array) }
      end
    end

    def extract_html_cards(html, base_url, target_url)
      items = []
      blocks = html.scan(%r{<(?:article|li|div)[^>]*class=["'][^"']*(?:product|item|card|tile)[^"']*["'][^>]*>(.*?)</(?:article|li|div)>}mi)
      blocks.first(250).each do |blk|
        chunk = blk[0]
        next unless chunk.match?(/pok[eé]mon|etb|coffret\s+dresseur|booster|display/i)

        link_m = chunk.match(%r{<a[^>]+href=["']([^"'#]+)["'][^>]*>(.*?)</a>}mi)
        next unless link_m

        href = link_m[1]
        title_m = chunk.match(%r{<h[1-6][^>]*>(.*?)</h[1-6]>}mi)
        raw_title = title_m ? strip_tags(title_m[1]) : strip_tags(link_m[2])
        raw_title = link_m[0][/\btitle=["']([^"']+)["']/i, 1].to_s if raw_title.strip.length < 4
        next if raw_title.strip.length < 5

        price_m = chunk.match(/(?:CHF|Fr\.?)\s*(\d{1,4}(?:[.,']\d{1,2})?)|(\d{1,4}[.,]\d{2})\s*(?:CHF|Fr\.?)/i)
        price_val = price_m ? parse_price(price_m[1] || price_m[2]) : nil

        img_m = chunk.match(%r{<img[^>]+(?:data-src|src)=["']([^"']+)["']}i)
        out_of_stock = chunk.match?(/([eé]puis[eé]|rupture|indisponible|sold\s*out|out[- ]?of[- ]?stock|outofstock|ausverkauft|nicht\s*verf[uü]gbar|unavailable)/i)

        items << {
          title: raw_title,
          url: href,
          image_url: img_m ? img_m[1] : nil,
          price_chf: price_val,
          in_stock: false, # Must be verified on actual product page — never guess true from listing card!
          needs_page_verify: !out_of_stock
        }
      end

      # Single-page fallback (when user pasted a direct product URL)
      if items.empty?
        og_title = html[/<meta[^>]+property=["']og:title["'][^>]+content=["']([^"']+)["']/i, 1] ||
                   html[/<title[^>]*>(.*?)<\/title>/mi, 1]
        if og_title && og_title.match?(/pok[eé]mon/i)
          stock_info = extract_page_stock_status(html, base_url)
          items << {
            title: strip_tags(og_title),
            url: target_url,
            image_url: stock_info[:image_url],
            price_chf: stock_info[:price_chf],
            in_stock: stock_info[:in_stock],
            is_preorder: stock_info[:is_preorder],
            needs_page_verify: false
          }
        end
      end

      items
    end

    def make_product_id(store_id, external_id)
      "#{store_id}::#{external_id}"
    end

    def safe_json(str)
      return nil if str.nil? || str.strip.empty?

      JSON.parse(str)
    rescue JSON::ParserError
      nil
    end

    def parse_price(val)
      return nil if val.nil?
      return val.to_f.round(2) if val.is_a?(Numeric) && val.to_f > 0

      cleaned = val.to_s.gsub("'", '').gsub(',', '.').gsub(/[^\d.]/, '')
      return nil if cleaned.empty?

      f = cleaned.to_f.round(2)
      f > 0 ? f : nil
    end

    def strip_tags(str)
      decode_html(str.to_s.gsub(/<[^>]+>/, ' ')).gsub(/\s+/, ' ').strip
    end

    def decode_html(str)
      CGI.unescapeHTML(str.to_s)
    rescue StandardError
      str.to_s
    end

    def absolutize_url(url, base_url, fallback)
      u = url.to_s.strip
      return fallback if u.empty?
      return u if u.start_with?('http://', 'https://')
      return "https:#{u}" if u.start_with?('//')
      return "#{base_url}#{u}" if u.start_with?('/')

      "#{base_url}/#{u}"
    end
  end
end
