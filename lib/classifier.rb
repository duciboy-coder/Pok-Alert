# frozen_string_literal: true

module PokeAlert
  module Classifier
    # Ordered newest -> oldest for blocks Méga-Évolution (ME) and Écarlate et Violet (EV)
    POKEMON_SETS = [
      # --- BLOC MEGA-EVOLUTION ---
      {
        code: 'ME07', block: 'ME', name: 'ME07 Poings Fluides',
        regex: /\b(me0?7|poings?\s+fluides?|flowing\s+fists?)\b/i
      },
      {
        code: 'ME06', block: 'ME', name: 'ME06 Règne Delta',
        regex: /\b(me0?6|regne\s+delta|delta\s+reign)\b/i
      },
      {
        code: 'ME05.5', block: 'ME', name: 'ME05.5 30ᵉ Anniversaire',
        regex: /\b(me0?5\.5|30[eè]?\s*anniversaire|30\s*ans|30th\s*(anniversary|celebration))\b/i
      },
      {
        code: 'ME05', block: 'ME', name: 'ME05 Nuit Noire',
        regex: /\b(me0?5|nuit\s+noire|dark\s+night|pitch\s+black)\b/i
      },
      {
        code: 'ME04', block: 'ME', name: 'ME04 Chaos Ascendant',
        regex: /\b(me0?4|chaos\s+ascendant|rising\s+chaos|ascending\s+chaos|chaos\s+rising)\b/i
      },
      {
        code: 'ME03', block: 'ME', name: 'ME03 Équilibre Parfait',
        regex: /\b(me0?3|equilibre\s+parfait|perfect\s+balance|perfect\s+order)\b/i
      },
      {
        code: 'ME02.5', block: 'ME', name: 'ME02.5 Héros Transcendants',
        regex: /\b(me0?2\.5|me2\.5|heros\s+transcendants?|transcendent\s+heroes|ascended\s+heroes)\b/i
      },
      {
        code: 'ME02', block: 'ME', name: 'ME02 Flammes Fantasmagoriques',
        regex: /\b(me0?2|flammes?\s+fantasmagoriques?|phantasmal\s+flames?)\b/i
      },
      {
        code: 'ME01', block: 'ME', name: 'ME01 Méga-Évolution',
        regex: /\b(me0?1|mega[- ]?evolution)\b/i
      },

      # --- BLOC ECARLATE ET VIOLET ---
      {
        code: 'EV10.5', block: 'EV', name: 'EV10.5 Foudre Noire / Flamme Blanche',
        regex: /\b(ev10\.5|sv10\.5|flamme\s+blanche|foudre\s+noire|black\s+bolt|white\s+flare)\b/i
      },
      {
        code: 'EV10', block: 'EV', name: 'EV10 Rivalités Destinées',
        regex: /\b(ev10|sv10|rivalites?\s+destinees?|destined\s+rivals?)\b/i
      },
      {
        code: 'EV09', block: 'EV', name: 'EV09 Aventures Ensemble',
        regex: /\b(ev0?9|sv0?9|aventures?\s+ensemble|journey\s+together)\b/i
      },
      {
        code: 'EV8.5', block: 'EV', name: 'EV8.5 Évolutions Prismatiques',
        regex: /\b(ev0?8\.5|sv0?8\.5|evolutions?\s+prismatiques?|prismatic\s+evolutions?)\b/i
      },
      {
        code: 'EV08', block: 'EV', name: 'EV08 Étincelles Déferlantes',
        regex: /\b(ev0?8|sv0?8|etincelles?\s+deferlantes?|surging\s+sparks?)\b/i
      },
      {
        code: 'EV07', block: 'EV', name: 'EV07 Couronne Stellaire',
        regex: /\b(ev0?7|sv0?7|couronne\s+stellaire|stellar\s+crown)\b/i
      },
      {
        code: 'EV6.5', block: 'EV', name: 'EV6.5 Fable Nébuleuse',
        regex: /\b(ev0?6\.5|sv0?6\.5|fable\s+nebuleuse|shrouded\s+fable)\b/i
      },
      {
        code: 'EV06', block: 'EV', name: 'EV06 Mascarade Crépusculaire',
        regex: /\b(ev0?6|sv0?6|mascarade\s+crepusculaire|twilight\s+masquerade)\b/i
      },
      {
        code: 'EV05', block: 'EV', name: 'EV05 Forces Temporelles',
        regex: /\b(ev0?5|sv0?5|forces?\s+temporelles?|temporal\s+forces?)\b/i
      },
      {
        code: 'EV4.5', block: 'EV', name: 'EV4.5 Destinées de Paldea',
        regex: /\b(ev0?4\.5|sv0?4\.5|destinees?\s+de\s+paldea|paldean\s+fates?)\b/i
      },
      {
        code: 'EV04', block: 'EV', name: 'EV04 Faille Paradoxe',
        regex: /\b(ev0?4|sv0?4|faille\s+paradoxe|paradox\s+rift)\b/i
      },
      {
        code: 'EV3.5', block: 'EV', name: 'EV3.5 Pokémon 151',
        regex: /\b(ev0?3\.5|sv0?3\.5|151)\b/i
      },
      {
        code: 'EV03', block: 'EV', name: 'EV03 Flammes Obsidiennes',
        regex: /\b(ev0?3|sv0?3|flammes?\s+obsidiennes?|obsidian\s+flames?)\b/i
      },
      {
        code: 'EV02', block: 'EV', name: 'EV02 Évolutions à Paldea',
        regex: /\b(ev0?2|sv0?2|evolutions?\s+a\s+paldea|paldea\s+evolved)\b/i
      },
      {
        code: 'EV01', block: 'EV', name: 'EV01 Écarlate et Violet',
        regex: /\b(ev0?1|sv0?1|ecarlate\s+et\s+violet|scarlet\s*&\s*violet)\b/i
      }
    ].freeze

    OTHER_TCG_REGEX = /\b(one\s*piece|magic\s*:?\s*the\s*gathering|mtg|yu-?gi-?oh|lorcana|flesh\s*and\s*blood|star\s*wars\s*unlimited|digimon\s*card|dragon\s*ball\s*super|riftbound|altered\s*tcg|warhammer)\b/i

    ACCESSORY_REGEX = /\b(sleeve|pochettes?|protege[- ]?cartes?|toploader|top\s*loader|binder|classeur|portfolio|playmat|tapis\s*de\s*jeu|deck\s*box|boite\s*de\s*rangement|acrylique|acrylic|evoretro|crystal\s*box|protection\s+(?:pour\s+)?(?:acrylic|acrylique|pvc|crystal|souple|rigide|etb|display|coffret|booster|boite)|pvc\s*souple|display\s*case|protector|protege\s*etb|protege\s*display|peluche|plush|figurine|funko|pop!|mug|t-?shirt|casquette|sac\s*a\s*dos|puzzle|lego|switch|nintendo\s*switch|jeu\s*video)\b/i

    SINGLE_CARD_REGEX = /(\b\d{1,3}\/\d{2,3}\b|\b(psa|bgs|cgc|pca|ccc|collect\s*aura)\s*\d|\bcarte\s*a\s*l['’]?unite\b|\bsingle\s*card\b|\bnear\s*mint\b|\bplayed\b|\bgradee?\b|\bfull\s*art\b|\bsecret\s*rare\b|\balt\s*art\b|\bsir\b|\bsar\b|\bpromo\s*swsh\d|\bpromo\s*svp\d|\bholo\s*reverse\b)/i

    SEALED_STRONG_REGEX = /\b(etb|coffret\s*dresseur|elite\s*trainer|display|booster\s*box|booster\s*bundle|bundle|coffret|tripack|duopack|blister|booster|pokebox|mini[- ]?tin|tin|valisette|academie\s*de\s*combat|battle\s*deck|deck\s*combat|ultra[- ]?premium|upc|spc|super[- ]?premium|calendrier|chest|collector\s*chest|boite\s*de\s*36|boite\s*de\s*18|pack\s*d['’]?avant[- ]?premiere|build\s*&\s*battle|boitier\s*strategies?)\b/i

    # Plafonds raisonnables proches du MSRP suisse (CHF) pour bloquer les prix scalpers (~2x MSRP)
    MSRP_MAX_CHF = {
      'ETB' => 90.0,
      'Bundle' => 55.0,
      'Display' => 250.0,
      'Booster' => 25.0,
      'Tin' => 45.0,
      'Coffret' => 85.0,
      'Deck' => 45.0
    }.freeze

    UPC_MAX_CHF = 220.0

    STOP_TOKENS = %w[
      pokemon tcg jcc carte cartes card cards fr fra francais french vf en eng anglais english
      de deu deutsch allemand german it ita italiano jp jap jpn japonais japanese
      coffret dresseur elite trainer box etb display booster boosters pack packs bundle
      pokebox tin mini deck collection boite lot pour avec edition serie bloc
      de du des la le les et ou sur en au aux un une par
      me01 me02 me02.5 me2.5 me03 me04 me05 me05.5 me5.5 me06
      ev01 ev02 ev03 ev3.5 ev03.5 ev04 ev4.5 ev04.5 ev05 ev06 ev6.5 ev06.5 ev07 ev08 ev8.5 ev08.5 ev09 ev10 ev10.5
      sv01 sv02 sv03 sv3.5 sv04 sv4.5 sv05 sv06 sv6.5 sv07 sv08 sv8.5 sv09 sv10 sv10.5
      mega evolution ecarlate violet scarlet
    ].freeze

    module_function

    def max_fair_price_chf(category:, title: '')
      t = normalize(title)
      if category == 'Coffret' && t.match?(/\b(ultra[- ]?premium|super[- ]?premium|upc|spc)\b/)
        return UPC_MAX_CHF
      end
      MSRP_MAX_CHF[category]
    end

    def abusive_price?(category:, price_chf:, title: '')
      return false if price_chf.nil? || price_chf.to_f <= 0

      cap = max_fair_price_chf(category: category, title: title)
      return false unless cap

      price_chf.to_f > cap
    end

    def estimate_booster_count(category:, title: '', language: 'FR')
      t = normalize(title)
      # Cases / bulk displays of displays are multi-box, don't mislabel as single product
      return nil if t.match?(/\b(case\s*de\s*\d+|master\s*case|display\s*de\s*\d+\s*etb|lot\s*de\s*\d+\s*etb)\b/)

      # Explicit booster count in title (e.g. "36 boosters", "18 boosters", "6 boosters")
      if (m = t.match(/\b(\d{1,2})\s*boosters?\b/))
        n = m[1].to_i
        return n if n >= 1 && n <= 36
      end
      if (m = t.match(/\bboite\s+de\s+(\d{1,2})\b/))
        n = m[1].to_i
        return n if n >= 6 && n <= 36
      end

      return 18 if t.match?(/\b(demi[- ]?display|half[- ]?display|18er)\b/)
      return 3 if t.match?(/\b(tripack|tri-pack|3[- ]?pack|blister\s*3)\b/)
      return 2 if t.match?(/\b(duopack|duo-pack|2[- ]?pack|mini[- ]?tin)\b/)

      case category
      when 'ETB'
        9
      when 'Bundle'
        6
      when 'Display'
        language == 'JP' ? 30 : 36
      when 'Booster'
        1
      when 'Tin'
        t.match?(/\bvalisette|collector\s*chest\b/) ? 6 : 4
      when 'Coffret'
        if t.match?(/\b(ultra[- ]?premium|super[- ]?premium|upc|spc)\b/)
          16
        elsif t.match?(/\bcollection\s*classeur|binder\s*collection\b/)
          5
        elsif t.match?(/\bcollection\s*poster|poster\s*collection\b/)
          3
        else
          4
        end
      else
        nil
      end
    end

    def msrp_evaluation(category:, price_chf:, title: '', language: 'FR')
      return { tier: nil, label: nil, ref: nil, booster_count: nil, price_per_booster: nil } if price_chf.nil? || price_chf.to_f <= 0

      p = price_chf.to_f
      t = normalize(title)
      b_count = estimate_booster_count(category: category, title: title, language: language)
      ppb = (b_count && b_count > 0) ? (p / b_count).round(2) : nil

      # Skip MSRP badge on multi-unit cases
      if t.match?(/\b(case\s*de\s*\d+|master\s*case|display\s*de\s*\d+\s*etb)\b/)
        return { tier: nil, label: nil, ref: nil, booster_count: nil, price_per_booster: nil }
      end

      low, mid, ref = case category
                      when 'ETB'
                        [69.95, 85.0, '59–69 CHF']
                      when 'Bundle'
                        [39.95, 49.95, '35–40 CHF']
                      when 'Display'
                        if b_count == 18
                          [109.95, 129.95, '95–110 CHF']
                        elsif language == 'JP'
                          [79.95, 99.95, '60–80 CHF']
                        else
                          [215.0, 245.0, '180–215 CHF']
                        end
                      when 'Booster'
                        if b_count && b_count > 1
                          [(b_count * 6.20).round(2), (b_count * 7.50).round(2), "#{(b_count * 5.5).round}–#{(b_count * 6.2).round} CHF"]
                        else
                          [6.20, 7.50, '5.50–6.20 CHF']
                        end
                      when 'Tin'
                        if t.match?(/\bmini[- ]?tin\b/)
                          [14.95, 18.95, '12–15 CHF']
                        else
                          [29.95, 37.95, '25–30 CHF']
                        end
                      when 'Coffret'
                        if t.match?(/\b(ultra[- ]?premium|super[- ]?premium|upc|spc)\b/)
                          [169.95, 205.0, '140–170 CHF']
                        else
                          [49.95, 69.95, '25–50 CHF']
                        end
                      when 'Deck'
                        [24.95, 34.95, '15–25 CHF']
                      else
                        [nil, nil, nil]
                      end

      tier, label = if low.nil?
                      [nil, nil]
                    elsif p <= low
                      ['msrp', 'Prix MSRP']
                    elsif p <= mid
                      ['fair', 'Correct']
                    else
                      ['high', 'Au-dessus MSRP']
                    end

      {
        tier: tier,
        label: label,
        ref: ref,
        booster_count: b_count,
        price_per_booster: ppb
      }
    end

    def enrich_product(row)
      ev = msrp_evaluation(
        category: row['category'],
        price_chf: row['price_chf'],
        title: row['title'],
        language: row['language'] || 'FR'
      )
      canon = canonical_info(row, booster_count: ev[:booster_count])
      row.merge(
        'booster_count' => ev[:booster_count],
        'price_per_booster' => ev[:price_per_booster],
        'msrp_tier' => ev[:tier],
        'msrp_label' => ev[:label],
        'msrp_ref' => ev[:ref],
        'canonical_key' => canon[:key],
        'canonical_title' => canon[:title]
      )
    end

    KNOWN_CHARACTERS = [
      [/mega[- ]?dracaufeu/i, 'Méga-Dracaufeu'],
      [/mega[- ]?amphinobi/i, 'Méga-Amphinobi'],
      [/mega[- ]?zygarde/i, 'Méga-Zygarde'],
      [/mega[- ]?florizarre/i, 'Méga-Florizarre'],
      [/mega[- ]?lucario/i, 'Méga-Lucario'],
      [/mega[- ]?gardevoir/i, 'Méga-Gardevoir'],
      [/mega[- ]?ectoplasma|mega[- ]?gengar/i, 'Méga-Ectoplasma'],
      [/mega[- ]?melodelfe|mega[- ]?clefable/i, 'Méga-Mélodelfe'],
      [/mega[- ]?darkrai/i, 'Méga-Darkrai'],
      [/mega[- ]?dracolosse/i, 'Méga-Dracolosse'],
      [/mega[- ]?zeraora/i, 'Méga-Zeraora'],
      [/mega[- ]?kangourex/i, 'Méga-Kangourex'],
      [/mega[- ]?latias/i, 'Méga-Latias'],
      [/mega[- ]?rayquaza/i, 'Méga-Rayquaza'],
      [/dracaufeu|charizard/i, 'Dracaufeu'],
      [/pikachu/i, 'Pikachu'],
      [/metamorph|ditto/i, 'Métamorph'],
      [/mentali/i, 'Mentali'],
      [/noctali|umbreon/i, 'Noctali'],
      [/nymphali|sylveon/i, 'Nymphali'],
      [/lucario/i, 'Lucario'],
      [/gardevoir/i, 'Gardevoir'],
      [/victini/i, 'Victini'],
      [/zarude/i, 'Zarude'],
      [/evoli|eevee/i, 'Évoli'],
      [/mewtwo/i, 'Mewtwo'],
      [/amphinobi|greninja/i, 'Amphinobi']
    ].freeze

    def detect_character(t)
      KNOWN_CHARACTERS.each do |rx, label|
        return label if t.match?(rx)
      end
      nil
    end

    def canonical_info(row, booster_count: nil)
      title = row['title'].to_s.strip
      cat = row['category'].to_s
      set_name = row['set_name'].to_s.strip
      t = normalize(title)
      is_case = t.match?(/\b(case|carton|master\s*case|display\s*de\s*\d+\s*etb)\b/)
      is_pc = t.match?(/\bpokemon\s*center\b/)
      variant_parts = []
      variant_parts << 'Foudre Noire' if set_name.include?('Foudre Noire') && t.include?('foudre noire') && !t.include?('flamme blanche')
      variant_parts << 'Flamme Blanche' if set_name.include?('Flamme Blanche') && t.include?('flamme blanche') && !t.include?('foudre noire')
      variant_parts << 'Pokémon Center' if is_pc
      variant_parts << 'Case' if is_case

      if !set_name.empty?
        case cat
        when 'ETB'
          if set_name.start_with?('ME01')
            variant_parts << 'Lucario' if t.include?('lucario') && !t.include?('gardevoir')
            variant_parts << 'Gardevoir' if t.include?('gardevoir') && !t.include?('lucario')
          end
          suffix = variant_parts.empty? ? '' : " (#{variant_parts.join(' · ')})"
          key = "etb|#{normalize(set_name)}|#{normalize(variant_parts.join('-'))}"
          return { key: key, title: "Coffret Dresseur d'Élite (ETB) — #{set_name}#{suffix}" }

        when 'Display'
          if t.match?(/\bmini[- ]?boit|mini[- ]?tin/)
            key = "display|#{normalize(set_name)}|mini-tins"
            return { key: key, title: "Display Mini-Tins — #{set_name}" }
          elsif booster_count == 18 || t.match?(/\bdemi[- ]?display|18\s*boosters?\b/)
            key = "display|#{normalize(set_name)}|18"
            return { key: key, title: "Demi-Display (18 Boosters) — #{set_name}" }
          else
            suffix = variant_parts.empty? ? '' : " (#{variant_parts.join(' · ')})"
            key = "display|#{normalize(set_name)}|36|#{normalize(variant_parts.join('-'))}"
            return { key: key, title: "Display (36 Boosters) — #{set_name}#{suffix}" }
          end

        when 'Bundle'
          suffix = variant_parts.empty? ? '' : " (#{variant_parts.join(' · ')})"
          key = "bundle|#{normalize(set_name)}|#{normalize(variant_parts.join('-'))}"
          return { key: key, title: "Booster Bundle (6 Boosters) — #{set_name}#{suffix}" }

        when 'Booster'
          if t.match?(/\b(tripack|tri-pack|3[- ]?pack|three\s*pack)\b/)
            return { key: "booster|#{normalize(set_name)}|tripack", title: "Tripack (3 Boosters) — #{set_name}" }
          elsif t.match?(/\b(duopack|duo-pack|2[- ]?pack)\b/)
            char = detect_character(t)
            c_part = char ? " #{char}" : ''
            return { key: "booster|#{normalize(set_name)}|duopack|#{normalize(char)}", title: "Duopack (2 Boosters)#{c_part} — #{set_name}" }
          elsif t.match?(/\b(blister|sleeved)\b/)
            return { key: "booster|#{normalize(set_name)}|blister", title: "Booster sous Blister — #{set_name}" }
          else
            return { key: "booster|#{normalize(set_name)}|single", title: "Booster — #{set_name}" }
          end

        when 'Tin'
          if t.match?(/\bmini[- ]?tin|mini[- ]?boit/)
            return { key: "tin|#{normalize(set_name)}|mini-tin", title: "Mini-Tin — #{set_name}" }
          else
            char = detect_character(t)
            c_part = char ? " #{char}" : ''
            return { key: "tin|#{normalize(set_name)}|pokebox|#{normalize(char)}", title: "Pokébox#{c_part} — #{set_name}" }
          end

        when 'Coffret'
          if t.match?(/\b(ultra[- ]?premium|upc)\b/)
            return { key: "coffret|#{normalize(set_name)}|upc", title: "Coffret Ultra-Premium (UPC) — #{set_name}" }
          elsif t.match?(/\b(super[- ]?premium|spc)\b/)
            return { key: "coffret|#{normalize(set_name)}|spc", title: "Coffret Super-Premium (SPC) — #{set_name}" }
          elsif t.match?(/\bcollection\s*classeur|binder\s*collection\b/)
            return { key: "coffret|#{normalize(set_name)}|classeur", title: "Collection Classeur — #{set_name}" }
          elsif t.match?(/\bcollection\s*poster|poster\s*collection\b/)
            char = detect_character(t)
            c_part = char ? " #{char}" : ''
            return { key: "coffret|#{normalize(set_name)}|poster|#{normalize(char)}", title: "Collection Poster#{c_part} — #{set_name}" }
          elsif (char = detect_character(t))
            return { key: "coffret|#{normalize(set_name)}|#{normalize(char)}", title: "Coffret #{char} — #{set_name}" }
          end

        when 'Deck'
          char = detect_character(t)
          c_part = char ? " #{char}" : ''
          return { key: "deck|#{normalize(set_name)}|#{normalize(char)}", title: "Deck Combat#{c_part} — #{set_name}" }
        end
      else
        # Generic named products without a specific ME/EV set
        if cat == 'Tin' && t.include?('illumis') && t.match?(/\bmini[- ]?tin/)
          return { key: 'tin|generic|mini-tin-illumis', title: 'Mini-Tin — Illumis' }
        elsif cat == 'Tin' && (char = detect_character(t))
          return { key: "tin|generic|#{normalize(char)}", title: "Pokébox — #{char}" }
        elsif cat == 'Coffret' && (char = detect_character(t))
          return { key: "coffret|generic|#{normalize(char)}", title: "Coffret — #{char}" }
        end
      end

      # Clean fallback key & title (strips store prefixes like "Pokémon : ", "[FR]", "(FR)")
      tokens = distinctive_tokens(title, set_name).sort
      fallback_key = "#{cat.downcase}|#{normalize(set_name)}|#{tokens.first(6).join('-')}"
      fallback_key = "unique|#{row['id']}" if tokens.empty?
      clean_title = title.gsub(/\s*[\[\(]\s*(?:FR|fr|PRECO|PRÉCO|ME\d+(?:\.\d+)?|EV\d+(?:\.\d+)?|SV\d+(?:\.\d+)?)\s*[\]\)]/i, '')
                         .gsub(/\s+/, ' ').strip
      { key: fallback_key, title: clean_title.empty? ? title : clean_title }
    end

    def distinctive_tokens(title, set_name = nil)
      t = normalize(title)
      set_words = set_name ? normalize(set_name).scan(/[a-z0-9]+/) : []
      words = t.scan(/[a-z0-9]+/).reject do |w|
        w.length <= 1 || STOP_TOKENS.include?(w) || set_words.include?(w)
      end
      words.uniq
    end

    def sets_metadata
      POKEMON_SETS.map { |s| { code: s[:code], block: s[:block], name: s[:name] } }
    end

    def normalize(str)
      str.to_s
         .tr('ÉÈÊËÀÂÄÎÏÔÖÙÛÜÇéèêëàâäîïôöùûüç’ᵉ', "eeeeaaaiioouuuceeeeaaaiioouuuc'e")
         .downcase
    end

    def pokemon_tcg?(title, tags = '', product_type = '')
      t = normalize(title)
      combined = normalize("#{title} #{tags} #{product_type}")
      return false if combined.match?(OTHER_TCG_REGEX) && !t.include?('pokemon')

      has_pokemon = combined.match?(/pokemon|pokebox|pikachu|dracaufeu|evoli|umbreon|noctali|ectoplasma|rayquaza|mewtwo|dracolosse|ecarlate\s+et\s+violet|coffret\s+dresseur|mega[- ]?evolution|regne\s+delta/)
      has_tcg_hint = combined.match?(SEALED_STRONG_REGEX) || combined.match?(/\b(tcg|jcc|cartes?)\b/)
      has_pokemon && (has_tcg_hint || t.include?('pokemon'))
    end

    def classify(title:, tags: '', product_type: '', url: '', default_french: true)
      t = normalize(title)
      combined = normalize("#{title} #{tags} #{product_type} #{url}")

      category = detect_category(t)
      is_sealed = detect_sealed(t, combined, category)
      language = detect_language(t, normalize(tags), normalize(url), default_french)
      set_name = detect_set(t, combined)
      is_preorder = combined.match?(/\b(pre[- ]?commande|pre[- ]?order|vorbestellung|bientot\s+disponible|sortie\s+le)\b/)

      {
        category: category,
        is_sealed: is_sealed,
        language: language,
        set_name: set_name,
        is_preorder: is_preorder
      }
    end

    def detect_category(t)
      return 'ETB' if t.match?(/\b(etb|elite\s*trainer\s*box|coffret\s*dresseur\s*d'?elite|dresseur\s*d'?elite|top[- ]?trainer[- ]?box)\b/)
      return 'Display' if t.match?(/\b(display|booster\s*box|boite\s*de\s*36|boite\s*de\s*18|demi[- ]?display|case\s*de\s*\d+\s*display)\b/)
      return 'Bundle' if t.match?(/\b(booster\s*bundle|bundle|lot\s*de\s*6\s*boosters?)\b/)
      return 'Tin' if t.match?(/\b(pokebox|mini[- ]?tin|tin\b|boite\s*metal|valisette|collector\s*chest)\b/)
      return 'Coffret' if t.match?(/\b(coffret|ultra[- ]?premium|super[- ]?premium|\bupc\b|\bspc\b|collection\s*speciale|collection\s*premium|collection\s*poster|collection\s*classeur|collection\s*tournoi|boitier\s*strategies?|build\s*&\s*battle|calendrier)\b/)
      return 'Booster' if t.match?(/\b(tripack|tri-pack|duopack|duo-pack|blister|booster|checklane|sleeved\s*booster)\b/)
      return 'Deck' if t.match?(/\b(deck|academie\s*de\s*combat|battle\s*academy)\b/)

      'Autre'
    end

    def detect_sealed(t, combined, category)
      if t.match?(ACCESSORY_REGEX) && !t.match?(/\b(collection\s*classeur|binder\s*collection|coffret\s*.*figurine|coffret\s*.*pin)\b/)
        return false
      end

      return false if t.match?(SINGLE_CARD_REGEX) && !t.match?(SEALED_STRONG_REGEX)

      return true if %w[ETB Display Bundle Tin Coffret Booster Deck].include?(category)
      return true if combined.match?(SEALED_STRONG_REGEX)

      false
    end

    def detect_language(t, tags, url_s, default_french)
      text = "#{t} #{tags}"

      # 1. Explicit foreign language markers in title ALWAYS win over French shop defaults or set names!
      return 'JP' if t.match?(/(\b(jp|jap|jpn|japonais|japonaise|japanese|japan|japanisch|giapponese)\b|\[jp\]|\(jp\)|\(jap\)|\b(sv|s|sm|m)\d+[a-z]\b)/)
      return 'KR' if t.match?(/(\b(kr|kor|cor|coreen|coreenne|korean|coreano|koreanisch)\b|\[kr\]|\(kr\))/)
      return 'CN' if t.match?(/(\b(cn|chinois|chinoise|chinese|s-?chinese|t-?chinese|cinese|chinesisch|gem\s*pack|cbb\d+c|slim\s+black)\b|\[cn\]|\(cn\))/)
      return 'IT' if t.match?(/(\b(it|ita|italien|italienne|italiano|italian|italienisch)\b|\[it\]|\(it\)|\(ita\)|\bset\s+allenatore\s+fuoriclasse\b|\bbustina\b|\bcollezione\b)/)
      return 'DE' if t.match?(/(\b(de|deu|ger|all|deutsch|allemand|allemande|german|tedesco|top[- ]?trainer[- ]?box|sammelkarten|boosterpack\s*de|einzelkarten|kaufen)\b|\[de\]|\(de\)|\(all\))/)
      return 'EN' if t.match?(/(\b(en|eng|ang|anglais|anglaise|english|englisch|inglese|us\s*version)\b|\[en\]|\(en\)|\(us\)|\(ang\))/)

      # 2. Explicit French markers in title
      return 'FR' if t.match?(/(\b(fr|fra|francais|francaise|french|vf|franzosisch|franzoesisch|francese)\b|\[fr\]|\(fr\)|coffret|dresseur|ecarlate\s+et\s+violet|evolutions?\s+prismatiques?|etincelles?\s+deferlantes?|couronne\s+stellaire|fable\s+nebuleuse|mascarade\s+crepusculaire|forces?\s+temporelles?|destinees?\s+de\s+paldea|faille\s+paradoxe|flammes?\s+obsidiennes?|aventures?\s+ensemble|rivalites?\s+destinees?|zenith\s+supreme|pokebox|tripack|valisette|boite\s+de\s+\d+\s+boosters|anniversaire|precommande|regne\s+delta|nuit\s+noire|chaos\s+ascendant|equilibre\s+parfait|heros\s+transcendants?|flammes?\s+fantasmagoriques?)/)

      # 3. Secondary check on tags / URL
      return 'JP' if text.match?(/\b(japonais|japonaise|japanese|jpn|japanisch|giapponese)\b/) || url_s.match?(/[-_\/](jp|jap|japonais|japanese)[-_\/]?/)
      return 'CN' if text.match?(/\b(chinois|chinoise|chinese)\b/) || url_s.match?(/[-_\/](cn|chinois|chinoise|chinese)[-_\/]?/)
      return 'IT' if text.match?(/\b(italiano|italien|italienne|italian|ita)\b/) || url_s.match?(/[-_\/](it|ita|italiano|italian|italien)[-_\/]?/)
      return 'DE' if text.match?(/\b(deutsch|allemand|allemande|german|ger)\b/) || url_s.match?(/[-_\/](de|deu|deutsch|allemand)[-_\/]?/)
      return 'EN' if text.match?(/\b(anglais|anglaise|english|englisch|inglese)\b/) || url_s.match?(/[-_\/](en|eng|english|anglais)[-_\/]?/)
      return 'FR' if text.match?(/\b(francais|francaise|french|franzosisch|franzoesisch|francese)\b/) || url_s.match?(/[-_\/](fr|francais|french|franzosisch)[-_\/]?/)

      if t.match?(/\b(elite\s+trainer\s+box|booster\s+box|sword\s*&?\s*shield|scarlet\s*&?\s*violet|sun\s*&?\s*moon|ultra[- ]?premium\s+collection|surging\s+sparks|prismatic\s+evolutions|stellar\s+crown|twilight\s+masquerade|temporal\s+forces|shrouded\s+fable|journey\s+together|destined\s+rivals|paldean\s+fates|obsidian\s+flames|paradox\s+rift|crown\s+zenith|evolving\s+skies|brilliant\s+stars|lost\s+origin|silver\s+tempest|fusion\s+strike|chilling\s+reign|primal\s+clash|crimson\s+invasion|sleeved\s+booster|celebrations|phantasmal\s+flames|30th\s+celebration|25th\s+anniversary)\b/)
        return 'EN'
      end

      default_french ? 'FR' : 'AUTRE'
    end

    def detect_set(t, combined = nil)
      # Check title first (more specific than tags/URL), with ME01/EV01 generic block names checked last
      POKEMON_SETS.each do |s|
        return s[:name] if t.match?(s[:regex])
      end
      if combined && combined != t
        POKEMON_SETS.each do |s|
          next if %w[ME01 EV01].include?(s[:code])
          return s[:name] if combined.match?(s[:regex])
        end
      end
      nil
    end
  end
end
