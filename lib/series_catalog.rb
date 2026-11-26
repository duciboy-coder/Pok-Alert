# frozen_string_literal: true

require_relative 'classifier'

module PokeAlert
  module SeriesCatalog
    SPECIAL_SETS = %w[ME05.5 ME02.5 EV10.5 EV8.5 EV6.5 EV4.5 EV3.5].freeze

    module_function

    def all_reference_items
      @all_reference_items ||= build_reference_items
    end

    def build_reference_items
      items = []

      Classifier::POKEMON_SETS.each do |set_info|
        code = set_info[:code]
        set_name = set_info[:name]
        norm_set = Classifier.normalize(set_name)
        is_special = SPECIAL_SETS.include?(code)

        # 1. ETB (every set has an ETB; EV10.5 has Foudre Noire & Flamme Blanche)
        if code == 'EV10.5'
          items << ref_item(set_info, 'ETB', "etb|#{norm_set}|foudre noire", "Coffret Dresseur d'Élite (ETB) — #{set_name} (Foudre Noire)", '59–69 CHF', 9, 'Foudre Noire')
          items << ref_item(set_info, 'ETB', "etb|#{norm_set}|flamme blanche", "Coffret Dresseur d'Élite (ETB) — #{set_name} (Flamme Blanche)", '59–69 CHF', 9, 'Flamme Blanche')
        else
          items << ref_item(set_info, 'ETB', "etb|#{norm_set}|", "Coffret Dresseur d'Élite (ETB) — #{set_name}", '59–69 CHF', 9)
        end

        # 2. Display 36 Boosters (mainline expansions only)
        unless is_special
          items << ref_item(set_info, 'Display', "display|#{norm_set}|36|", "Display (36 Boosters) — #{set_name}", '180–215 CHF', 36)
        end

        # 3. Booster Bundle (6 Boosters) — every ME & EV set
        if code == 'EV10.5'
          items << ref_item(set_info, 'Bundle', "bundle|#{norm_set}|foudre noire", "Booster Bundle (6 Boosters) — #{set_name} (Foudre Noire)", '35–40 CHF', 6, 'Foudre Noire')
          items << ref_item(set_info, 'Bundle', "bundle|#{norm_set}|flamme blanche", "Booster Bundle (6 Boosters) — #{set_name} (Flamme Blanche)", '35–40 CHF', 6, 'Flamme Blanche')
        else
          items << ref_item(set_info, 'Bundle', "bundle|#{norm_set}|", "Booster Bundle (6 Boosters) — #{set_name}", '35–40 CHF', 6)
        end

        # 4. Special-set iconic sealed items vs Mainline Tripack + Booster
        if is_special
          items << ref_item(set_info, 'Tin', "tin|#{norm_set}|mini-tin", "Mini-Tin — #{set_name}", '12–15 CHF', 2)
          if %w[ME05.5 EV8.5 EV3.5].include?(code)
            items << ref_item(set_info, 'Coffret', "coffret|#{norm_set}|classeur", "Collection Classeur — #{set_name}", '35–45 CHF', 5)
            items << ref_item(set_info, 'Coffret', "coffret|#{norm_set}|poster|", "Collection Poster — #{set_name}", '20–25 CHF', 3)
          end
          if %w[ME05.5 EV3.5].include?(code)
            items << ref_item(set_info, 'Coffret', "coffret|#{norm_set}|upc", "Coffret Ultra-Premium (UPC) — #{set_name}", '140–170 CHF', 16)
          elsif code == 'EV8.5'
            items << ref_item(set_info, 'Coffret', "coffret|#{norm_set}|spc", "Coffret Super-Premium (SPC) — #{set_name}", '140–170 CHF', 16)
          end
        else
          items << ref_item(set_info, 'Booster', "booster|#{norm_set}|tripack", "Tripack (3 Boosters) — #{set_name}", '16–19 CHF', 3)
          items << ref_item(set_info, 'Booster', "booster|#{norm_set}|blister", "Booster sous Blister — #{set_name}", '5.50–6.20 CHF', 1)
          items << ref_item(set_info, 'Booster', "booster|#{norm_set}|single", "Booster — #{set_name}", '5.50–6.20 CHF', 1)
        end
      end

      items
    end

    def ref_item(set_info, category, canonical_key, canonical_title, msrp_ref, booster_count, custom_kw = nil)
      short_kw = custom_kw || set_info[:name].sub(/\A(?:ME|EV)\d+(?:\.\d+)?\s+/i, '')
      {
        'id' => "ref::#{canonical_key}",
        'store_id' => nil,
        'store_name' => nil,
        'store_type' => nil,
        'canton' => 'Suisse',
        'title' => canonical_title,
        'canonical_title' => canonical_title,
        'canonical_key' => canonical_key,
        'url' => nil,
        'image_url' => nil,
        'price_chf' => nil,
        'compare_at_price' => nil,
        'in_stock' => 0,
        'is_preorder' => 0,
        'category' => category,
        'language' => 'FR',
        'is_sealed' => 1,
        'set_name' => set_info[:name],
        'set_code' => set_info[:code],
        'set_block' => set_info[:block],
        'booster_count' => booster_count,
        'price_per_booster' => nil,
        'msrp_tier' => nil,
        'msrp_label' => nil,
        'msrp_ref' => msrp_ref,
        'is_followed' => false,
        'is_grouped' => true,
        'is_placeholder' => true,
        'stores_total' => 0,
        'stores_in_stock' => 0,
        'offers_count' => 0,
        'store_offers' => [],
        'watch_keyword' => short_kw
      }
    end

    def filter_items(set_name: nil, category: nil, search: nil)
      q = search && !search.strip.empty? ? Classifier.normalize(search.strip) : nil

      all_reference_items.select do |it|
        if set_name && !set_name.empty? && set_name != 'ALL'
          if set_name == 'BLOCK_ME'
            next false unless it['set_block'] == 'ME'
          elsif set_name == 'BLOCK_EV'
            next false unless it['set_block'] == 'EV'
          elsif set_name == 'BLOCK_ME_EV'
            next false unless %w[ME EV].include?(it['set_block'])
          else
            next false unless it['set_name'] == set_name
          end
        end

        if category && !category.empty? && category != 'ALL'
          next false unless it['category'] == category
        end

        if q
          hay = Classifier.normalize("#{it['title']} #{it['set_name']} #{it['category']}")
          next false unless hay.include?(q)
        end

        true
      end
    end
  end
end
