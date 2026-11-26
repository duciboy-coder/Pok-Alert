# frozen_string_literal: true

require 'date'

module PokeAlert
  # Calendrier officiel des sorties JCC Pokémon en français (FR) — 2025 à 2027
  FRENCH_RELEASES = [
    {
      id: 'me07-poings-fluides',
      code: 'ME07',
      title: 'Méga-Évolution – Poings Fluides',
      release_date: '2027-02-06',
      kind: 'extension',
      set_name: 'ME07 Poings Fluides',
      watch_keyword: 'Poings Fluides',
      highlights: 'Méga-Lucario Z-ex, Méga-Absol Z-ex, Méga-Carchacrok Z-ex',
      products_expected: 'Display 36 boosters, ETB (promo Riolu), Booster Bundle, Tripacks, Boosters',
      note: 'Première extension majeure 2027 (sortie officielle désormais le samedi).'
    },
    {
      id: 'pokemon-day-2027',
      code: 'COFFRET',
      title: 'Collection Pokémon Day 2027 & Mini-Tins Eaux Merveilleuses',
      release_date: '2027-01-29',
      kind: 'coffret',
      set_name: nil,
      search_query: 'Pokémon Day 2027',
      watch_keyword: 'Pokémon Day 2027',
      highlights: 'Carte promotionnelle exclusive Pikachu + Mini-Tins collector',
      products_expected: 'Coffret Pokémon Day 2027, Mini-Tins Eaux Merveilleuses',
      note: 'Sortie traditionnelle anniversaire fin janvier (quantités limitées).'
    },
    {
      id: 'me07-avant-premiere',
      code: 'ME07',
      title: 'Avant-premières ME07 : Poings Fluides',
      release_date: '2027-01-23',
      kind: 'event',
      set_name: 'ME07 Poings Fluides',
      watch_keyword: 'Poings Fluides',
      highlights: 'Tournois d’avant-première en boutiques indépendantes suisses',
      products_expected: 'Boîtiers Stratégies et Combats (Build & Battle) ME07',
      note: '2 semaines avant la sortie nationale — idéal pour précommander les displays FR.'
    },
    {
      id: 'saint-valentin-2027',
      code: 'COFFRET',
      title: 'Coffret Saint-Valentin 2027 (FR)',
      release_date: '2027-01-15',
      kind: 'coffret',
      set_name: nil,
      search_query: 'Saint-Valentin',
      watch_keyword: 'Saint-Valentin',
      highlights: 'Coffret boîte collector thématique + mini-boosters & autocollants',
      products_expected: 'Coffret Saint-Valentin 2027',
      note: 'Date indicative mi-janvier 2027.'
    },
    {
      id: 'classeur-30-ans',
      code: 'ME05.5',
      title: 'Collection Classeur 30ᵉ Anniversaire (FR)',
      release_date: '2026-12-04',
      kind: 'coffret',
      set_name: 'ME05.5 30ᵉ Anniversaire',
      search_query: 'Collection Classeur',
      watch_keyword: '30e Anniversaire',
      highlights: 'Classeur 9 pochettes collector + 5 boosters 30ᵉ Anniversaire',
      products_expected: 'Collection Classeur 30ᵉ Anniversaire (MSRP ~35–45 CHF)',
      note: 'Très forte demande pour les fêtes de fin d’année !'
    },
    {
      id: 'me06-regne-delta',
      code: 'ME06',
      title: 'Méga-Évolution – Règne Delta',
      release_date: '2026-11-06',
      kind: 'extension',
      set_name: 'ME06 Règne Delta',
      watch_keyword: 'Règne Delta',
      highlights: 'Méga-Rayquaza-ex, promo Kyogre (ETB) — plus de 135 cartes',
      products_expected: 'Display 36, ETB, Booster Bundle, Tripack, Blisters',
      note: 'Extension principale actuelle — restocks fréquents en Suisse.'
    },
    {
      id: 'me05-5-30-ans',
      code: 'ME05.5',
      title: 'Extension Spéciale 30ᵉ Anniversaire (1996–2026)',
      release_date: '2026-09-16',
      kind: 'special',
      set_name: 'ME05.5 30ᵉ Anniversaire',
      watch_keyword: '30ᵉ Anniversaire',
      highlights: 'Collection Classique rétrospective & cartes commémoratives Pikachu',
      products_expected: 'ETB, Ultra-Premium Collection Soirée, Coffret Métamorph, Mini-Tins',
      note: 'Série anniversaire très recherchée — surveillez les restocks au MSRP.'
    },
    {
      id: 'me05-nuit-noire',
      code: 'ME05',
      title: 'Méga-Évolution – Nuit Noire',
      release_date: '2026-07-17',
      kind: 'extension',
      set_name: 'ME05 Nuit Noire',
      watch_keyword: 'Nuit Noire',
      highlights: 'Méga-Darkrai-ex, Méga-Zeraora-ex',
      products_expected: 'Display 36, ETB, Bundle, Tripacks',
      note: 'Série principale du bloc Méga-Évolution.'
    },
    {
      id: 'me04-chaos-ascendant',
      code: 'ME04',
      title: 'Méga-Évolution – Chaos Ascendant',
      release_date: '2026-05-22',
      kind: 'extension',
      set_name: 'ME04 Chaos Ascendant',
      watch_keyword: 'Chaos Ascendant',
      highlights: 'Méga-Amphinobi-ex, Méga-Floette-ex',
      products_expected: 'Display 36, ETB, Bundle, Coffret Premium Méga-Amphinobi',
      note: 'Série principale du bloc Méga-Évolution.'
    },
    {
      id: 'me03-equilibre-parfait',
      code: 'ME03',
      title: 'Méga-Évolution – Équilibre Parfait',
      release_date: '2026-03-27',
      kind: 'extension',
      set_name: 'ME03 Équilibre Parfait',
      watch_keyword: 'Équilibre Parfait',
      highlights: 'Méga-Zygarde-ex — région de Kalos',
      products_expected: 'Display 36, ETB, Bundle, Tripacks',
      note: 'Série principale du bloc Méga-Évolution.'
    },
    {
      id: 'me02-5-heros-transcendants',
      code: 'ME02.5',
      title: 'Héros Transcendants',
      release_date: '2026-01-30',
      kind: 'special',
      set_name: 'ME02.5 Héros Transcendants',
      watch_keyword: 'Héros Transcendants',
      highlights: 'Méga-Dracolosse-ex, Méga-Nanméouïe-ex',
      products_expected: 'ETB, Mini-Tins, Collections Poster',
      note: 'Extension spéciale du bloc Méga-Évolution.'
    },
    {
      id: 'me02-flammes-fantasmagoriques',
      code: 'ME02',
      title: 'Flammes Fantasmagoriques',
      release_date: '2025-11-14',
      kind: 'extension',
      set_name: 'ME02 Flammes Fantasmagoriques',
      watch_keyword: 'Flammes Fantasmagoriques',
      highlights: 'Méga-Dracaufeu X-ex, Méga-Ectoplasma-ex',
      products_expected: 'Display 36, ETB, Bundle, Boosters',
      note: 'Très forte demande autour de Méga-Dracaufeu X.'
    },
    {
      id: 'me01-mega-evolution',
      code: 'ME01',
      title: 'Méga-Évolution (Extension de base)',
      release_date: '2025-10-10',
      kind: 'extension',
      set_name: 'ME01 Méga-Évolution',
      watch_keyword: 'Méga-Évolution',
      highlights: 'Méga-Lucario-ex, Méga-Gardevoir-ex, Méga-Florizarre-ex',
      products_expected: 'Display 36, ETB Lucario / Gardevoir, Coffrets',
      note: 'Lancement officiel du bloc Méga-Évolution.'
    }
  ].freeze
end
