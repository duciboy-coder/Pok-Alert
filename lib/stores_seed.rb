# frozen_string_literal: true

module PokeAlert
  SWISS_STORES = [
    # --- MAGASINS INDEPENDANTS SUISSES ---
    {
      id: 'poke-swiss',
      name: 'Poké-Swiss',
      url: 'https://poke-swiss.ch',
      scan_url: 'https://poke-swiss.ch',
      store_type: 'independant',
      canton: 'Genève (GE)',
      adapter: 'shopify',
      default_french: true
    },
    {
      id: 'pikastore',
      name: 'Pika Store',
      url: 'https://pikastore.ch',
      scan_url: 'https://pikastore.ch',
      store_type: 'independant',
      canton: 'Suisse Romande',
      adapter: 'shopify',
      default_french: true
    },
    {
      id: 'pokemon-suisse',
      name: 'Pokémon-Suisse',
      url: 'https://pokemon-suisse.ch',
      scan_url: 'https://pokemon-suisse.ch',
      store_type: 'independant',
      canton: 'Valais (VS)',
      adapter: 'woocommerce',
      default_french: true
    },
    {
      id: 'swiss-pokeshop',
      name: 'Swiss-PokeShop',
      url: 'https://swiss-pokeshop.ch',
      scan_url: 'https://swiss-pokeshop.ch',
      store_type: 'independant',
      canton: 'Fribourg (FR)',
      adapter: 'shopify',
      default_french: true
    },
    {
      id: 'red-line',
      name: 'Red Line TCG',
      url: 'https://www.red-line.shop',
      scan_url: 'https://www.red-line.shop/5-pokemon',
      store_type: 'independant',
      canton: 'Genève (GE)',
      adapter: 'html',
      default_french: true
    },
    {
      id: 'geek-online',
      name: 'Geek Online',
      url: 'https://geek-online.ch',
      scan_url: 'https://geek-online.ch',
      store_type: 'independant',
      canton: 'Suisse Romande',
      adapter: 'woocommerce',
      default_french: true
    },
    {
      id: 'the-uncommon-shop',
      name: 'The Uncommon Shop',
      url: 'https://theuncommonshop.ch',
      scan_url: 'https://theuncommonshop.ch/produktkategorie/pokemon/booster-pokemon/',
      store_type: 'independant',
      canton: 'Suisse',
      adapter: 'html',
      default_french: false
    },
    {
      id: 'the-mana-shop',
      name: 'The Mana Shop',
      url: 'https://themanashop.ch',
      scan_url: 'https://themanashop.ch',
      store_type: 'independant',
      canton: 'Suisse',
      adapter: 'html',
      default_french: false
    },
    {
      id: 'la-taverne-du-jeu',
      name: 'La Taverne du Jeu',
      url: 'https://latavernedujeu.ch',
      scan_url: 'https://latavernedujeu.ch',
      store_type: 'independant',
      canton: 'Valais (VS)',
      adapter: 'auto',
      default_french: true
    },
    {
      id: 'mighty-games',
      name: 'Mighty Games',
      url: 'https://www.mightygames.ch',
      scan_url: 'https://www.mightygames.ch/fr/457-pokemon-jeu-de-cartes',
      store_type: 'independant',
      canton: 'Lausanne (VD)',
      adapter: 'html',
      default_french: true
    },
    {
      id: 'bdfancomics',
      name: 'BD Fan Comics',
      url: 'https://bdfancomics.ch',
      scan_url: 'https://bdfancomics.ch',
      store_type: 'independant',
      canton: 'Nyon (VD)',
      adapter: 'woocommerce',
      default_french: true
    },
    {
      id: 'sparkleaf',
      name: 'Sparkleaf',
      url: 'https://sparkleaf.ch',
      scan_url: 'https://sparkleaf.ch',
      store_type: 'independant',
      canton: 'Suisse',
      adapter: 'shopify',
      default_french: false
    },
    {
      id: 'twomoons',
      name: 'TwoMoons',
      url: 'https://www.twomoons.ch',
      scan_url: 'https://www.twomoons.ch/pokemon/',
      store_type: 'independant',
      canton: 'Zurich (ZH)',
      adapter: 'html',
      default_french: false
    },
    {
      id: 'amazingtoys',
      name: 'Amazingtoys',
      url: 'https://amazingtoys.ch',
      scan_url: 'https://amazingtoys.ch',
      store_type: 'independant',
      canton: 'Zurich (ZH)',
      adapter: 'auto',
      default_french: false
    },

    # --- NOUVEAUX MAGASINS INDEPENDANTS (SUISSE ROMANDE) ---
    {
      id: 'le-loup-bar',
      name: 'Le Loup Bar',
      url: 'https://leloupbar.ch',
      scan_url: 'https://leloupbar.ch',
      store_type: 'independant',
      canton: 'Carrouge (VD)',
      adapter: 'woocommerce',
      default_french: true
    },
    {
      id: 'ginko-cards',
      name: 'Ginko Cards',
      url: 'https://ginko-cards.ch',
      scan_url: 'https://ginko-cards.ch',
      store_type: 'independant',
      canton: 'Suisse Romande',
      adapter: 'woocommerce',
      default_french: true
    },
    {
      id: 'gamezest',
      name: 'Gamezest',
      url: 'https://www.gamezest.ch',
      scan_url: 'https://www.gamezest.ch/10-pokemon-jcc',
      store_type: 'independant',
      canton: 'Suisse Romande',
      adapter: 'html',
      default_french: true
    },
    {
      id: 'pokecado',
      name: 'Pokécado',
      url: 'https://www.pokecado.ch',
      scan_url: 'https://www.pokecado.ch/collections/neuheiten-pokemon-tcg-pokecado',
      store_type: 'independant',
      canton: 'Suisse',
      adapter: 'shopify',
      default_french: true
    },
    {
      id: 'pokereaves',
      name: 'PokeReaves',
      url: 'https://www.pokereaves.ch',
      scan_url: 'https://www.pokereaves.ch',
      store_type: 'independant',
      canton: 'Suisse',
      adapter: 'shopify',
      default_french: false
    },
    {
      id: 'magicarte',
      name: 'Magicarte',
      url: 'https://magicarte.ch',
      scan_url: 'https://magicarte.ch',
      store_type: 'independant',
      canton: 'Suisse Romande',
      adapter: 'auto',
      default_french: true
    },
    {
      id: 'birchler-cards',
      name: 'Birchler Cards & Collectibles',
      url: 'https://birchlercards.ch',
      scan_url: 'https://birchlercards.ch',
      store_type: 'independant',
      canton: 'Fully (VS)',
      adapter: 'woocommerce',
      default_french: true
    },
    {
      id: 'miixys-cards',
      name: "Miixy's Cards",
      url: 'https://miixyscards.ch',
      scan_url: 'https://miixyscards.ch',
      store_type: 'independant',
      canton: 'Suisse Romande',
      adapter: 'auto',
      default_french: true
    },

    # --- MAGASINS INDEPENDANTS SUISSE ALEMANIQUE (DE-CH) ---
    {
      id: 'wellplayed-ch',
      name: 'WellPlayed',
      url: 'https://www.wellplayed.ch',
      scan_url: 'https://www.wellplayed.ch/collections/pokemon',
      store_type: 'independant',
      canton: 'Zurich / Berne (ZH/BE)',
      adapter: 'shopify',
      default_french: false
    },
    {
      id: 'zadoys',
      name: 'Zadoys',
      url: 'https://zadoys.ch',
      scan_url: 'https://zadoys.ch/collections/alle-sealed-produkte',
      store_type: 'independant',
      canton: 'Suisse alémanique (DE)',
      adapter: 'shopify',
      default_french: false
    },
    {
      id: 'pokeuri',
      name: 'Pokeuri',
      url: 'https://pokeuri.ch',
      scan_url: 'https://pokeuri.ch',
      store_type: 'independant',
      canton: 'Uri / Suisse alémanique',
      adapter: 'shopify',
      default_french: false
    },
    {
      id: 'cardmaniac',
      name: 'Cardmaniac',
      url: 'https://cardmaniac.ch',
      scan_url: 'https://cardmaniac.ch',
      store_type: 'independant',
      canton: 'Suisse alémanique (DE)',
      adapter: 'shopify',
      default_french: false
    },
    {
      id: 'pikaversum',
      name: 'Pikaversum',
      url: 'https://pikaversum.ch',
      scan_url: 'https://pikaversum.ch',
      store_type: 'independant',
      canton: 'Suisse alémanique (DE)',
      adapter: 'shopify',
      default_french: false
    },
    {
      id: 'collectorsdeal',
      name: 'Collectorsdeal',
      url: 'https://collectorsdeal.ch',
      scan_url: 'https://collectorsdeal.ch',
      store_type: 'independant',
      canton: 'Suisse alémanique (DE)',
      adapter: 'shopify',
      default_french: false
    },
    {
      id: 'pokemonkarten-sg',
      name: 'Pokémon Karten Shop (Dombi)',
      url: 'https://www.pokemonkarten.ch',
      scan_url: 'https://www.pokemonkarten.ch/displays',
      store_type: 'independant',
      canton: 'St-Gall (SG)',
      adapter: 'html',
      default_french: false
    },
    {
      id: 'goodgames-bern',
      name: 'GoodGames Bern',
      url: 'https://www.goodgamesbern.ch',
      scan_url: 'https://www.goodgamesbern.ch/pokemon/sets/',
      store_type: 'independant',
      canton: 'Berne (BE)',
      adapter: 'html',
      default_french: false
    },
    {
      id: 'mr-packhouse',
      name: 'Mr. Packhouse',
      url: 'https://mrpackhouse.ch',
      scan_url: 'https://mrpackhouse.ch/collections/pokemon-karten-kaufen',
      store_type: 'independant',
      canton: 'Berne (BE)',
      adapter: 'shopify',
      default_french: false
    },
    {
      id: 'carab-lu',
      name: 'CARAB Trading Cards',
      url: 'https://carab.ch',
      scan_url: 'https://carab.ch',
      store_type: 'independant',
      canton: 'Lucerne (LU)',
      adapter: 'auto',
      default_french: false
    },
    {
      id: 'kabooom-zh',
      name: 'Kabooom!',
      url: 'https://kabooom.ch',
      scan_url: 'https://kabooom.ch',
      store_type: 'independant',
      canton: 'Zurich (ZH)',
      adapter: 'auto',
      default_french: false
    },
    {
      id: 'cardcollectors-zh',
      name: 'CardCollectors',
      url: 'https://cardcollectors.ch',
      scan_url: 'https://cardcollectors.ch',
      store_type: 'independant',
      canton: 'Wädenswil (ZH)',
      adapter: 'auto',
      default_french: false
    },
    {
      id: 'alcom-sz',
      name: 'Alcom',
      url: 'https://www.alcom.ch',
      scan_url: 'https://www.alcom.ch/index.php?hm=suche&suchbegriff=pokemon+tcg',
      store_type: 'independant',
      canton: 'Lachen (SZ)',
      adapter: 'html',
      default_french: false
    },

    # --- MAGASINS INDEPENDANTS SUISSE ITALOPHONE / TESSIN (IT-CH / TI) ---
    {
      id: 'grove-street-ti',
      name: 'Grove Street Store',
      url: 'https://grovestreetstore.ch',
      scan_url: 'https://grovestreetstore.ch',
      store_type: 'independant',
      canton: 'Lugano (TI)',
      adapter: 'auto',
      default_french: false
    },
    {
      id: 'amazingames-ti',
      name: 'AmazinGames',
      url: 'https://amazingames.ch',
      scan_url: 'https://amazingames.ch',
      store_type: 'independant',
      canton: 'Lugano (TI)',
      adapter: 'shopify',
      default_french: false
    },
    {
      id: 'pokekiosk-ti',
      name: 'Pokekiosk',
      url: 'https://pokekiosk.ch',
      scan_url: 'https://pokekiosk.ch',
      store_type: 'independant',
      canton: 'Lugano (TI)',
      adapter: 'auto',
      default_french: false
    },
    {
      id: 'lo-stregatto-ti',
      name: 'Lo Stregatto',
      url: 'https://lostregatto.ch',
      scan_url: 'https://lostregatto.ch',
      store_type: 'independant',
      canton: 'Locarno (TI)',
      adapter: 'auto',
      default_french: false
    },
    {
      id: 'smile-shop-ti',
      name: 'Smile Shop',
      url: 'https://smileonline.ch',
      scan_url: 'https://smileonline.ch',
      store_type: 'independant',
      canton: 'Locarno (TI)',
      adapter: 'woocommerce',
      default_french: false
    },
    {
      id: 'up-store-ti',
      name: 'Up Store',
      url: 'https://www.upstore.ch',
      scan_url: 'https://www.upstore.ch',
      store_type: 'independant',
      canton: "Sant'Antonino (TI)",
      adapter: 'auto',
      default_french: false
    },

    # --- GRANDES ENSEIGNES SUISSES ---
    {
      id: 'king-jouet-ch',
      name: 'King Jouet Suisse',
      url: 'https://www.king-jouet.ch',
      scan_url: 'https://www.king-jouet.ch/jeux-jouets/cartes-pokemon/page1.htm',
      store_type: 'grande_enseigne',
      canton: 'National (CH)',
      adapter: 'html',
      default_french: true
    },
    {
      id: 'galaxus-ch',
      name: 'Galaxus',
      url: 'https://www.galaxus.ch',
      scan_url: 'https://www.galaxus.ch/fr/s5/producttype/cartes-a-collectionner-1280?filter=t_bra%3D2492%2Ct_3791%3D135147',
      store_type: 'grande_enseigne',
      canton: 'National (CH)',
      adapter: 'html',
      default_french: true
    },
    {
      id: 'fnac-ch',
      name: 'Fnac Suisse',
      url: 'https://www.fr.fnac.ch',
      scan_url: 'https://www.fr.fnac.ch/SearchResult/ResultList.aspx?Search=pokemon+tcg+coffret+booster',
      store_type: 'grande_enseigne',
      canton: 'Suisse Romande',
      adapter: 'html',
      default_french: true
    },
    {
      id: 'manor-ch',
      name: 'Manor',
      url: 'https://www.manor.ch',
      scan_url: 'https://www.manor.ch/fr/search?q=pokemon+cartes',
      store_type: 'grande_enseigne',
      canton: 'National (CH)',
      adapter: 'html',
      default_french: true
    },
    {
      id: 'smyths-ch',
      name: 'Smyths Toys Suisse',
      url: 'https://www.smythstoys.com/ch/fr-ch',
      scan_url: 'https://www.smythstoys.com/ch/fr-ch/jouets/cartes-a-collectionner-et-jeux-de-cartes/pokemon-cartes-a-collectionner/c/SM06010319',
      store_type: 'grande_enseigne',
      canton: 'National (CH)',
      adapter: 'html',
      default_french: true
    },
    {
      id: 'interdiscount-ch',
      name: 'Interdiscount',
      url: 'https://www.interdiscount.ch',
      scan_url: 'https://www.interdiscount.ch/fr/search?search=pokemon%20cartes',
      store_type: 'grande_enseigne',
      canton: 'National (CH)',
      adapter: 'html',
      default_french: true
    },
    {
      id: 'wog-ch',
      name: 'World of Games (WoG)',
      url: 'https://www.wog.ch',
      scan_url: 'https://www.wog.ch/index.cfm/search/type/Trading-Cards/term/pokemon',
      store_type: 'grande_enseigne',
      canton: 'National (CH)',
      adapter: 'html',
      default_french: false
    },
    {
      id: 'brack-ch',
      name: 'Brack.ch',
      url: 'https://www.brack.ch',
      scan_url: 'https://www.brack.ch/search?query=pokemon+tcg',
      store_type: 'grande_enseigne',
      canton: 'National (CH)',
      adapter: 'html',
      default_french: false
    },
    {
      id: 'exlibris-ch',
      name: 'Ex Libris',
      url: 'https://www.exlibris.ch',
      scan_url: 'https://www.exlibris.ch/fr/recherche/?q=pokemon+cartes',
      store_type: 'grande_enseigne',
      canton: 'National (CH)',
      adapter: 'html',
      default_french: false
    },
    {
      id: 'orellfuessli-ch',
      name: 'Orell Füssli',
      url: 'https://www.orellfuessli.ch',
      scan_url: 'https://www.orellfuessli.ch/suche?sq=pokemon+tcg',
      store_type: 'grande_enseigne',
      canton: 'Suisse alémanique (DE)',
      adapter: 'html',
      default_french: false
    }
  ].freeze
end
