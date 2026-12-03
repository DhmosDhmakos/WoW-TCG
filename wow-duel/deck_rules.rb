module DeckRules
  # Anduin has no printed specialization. Rule 100.2c permits one talent tree.
  WARRIOR_TALENTS = {'Anger Management'=>'Arms', 'Cruelty'=>'Fury', 'Mortal Strike'=>'Arms', 'Last Stand'=>'Protection'}.freeze

  def card_restriction(hero,name)
    card = Duel::CARDS[name]
    return "#{name} cannot be included in a main deck" unless card && !card['token']
    return unless Duel::HERO_DATA.key?(hero)
    faction,role = Duel::HERO_DATA.fetch(hero)
    return "#{name} requires a #{card['faction']} hero" if card['faction'] && card['faction']!=faction
    return "#{name} requires #{card['classes'].join(' or ')}" if card['classes'] && !card['classes'].include?(role)
    return if hero=='Anduin Lothar' && WARRIOR_TALENTS.key?(name)
    allowed = card['talent_heroes']
    allowed = [card['required_hero']] if card['required_hero']
    allowed = ['Ta’zo'] if name=='Pyroblast'
    "#{name} requires #{allowed.join(' or ')}" if allowed && !allowed.include?(hero)
  end

  STARTER_IDS=%w[moonshadow elendril tazo graccus omedus timmo grennan radak warrax].freeze

  def starter_list?(hero,counts)
    @starter_lists ||= STARTER_IDS.to_h do |id|
      deck=JSON.parse(File.read(File.join(__dir__,"#{id}.json")))
      [deck.fetch('hero'),deck.fetch('cards')]
    end
    @starter_lists.key?(hero) && @starter_lists[hero]==counts
  end

  def deck_errors(hero,counts)
    errors=[]
    errors << 'Choose a supported hero' unless Duel::HERO_DATA.key?(hero)
    return errors+['Expected card names with copy counts'] unless counts.is_a?(Hash)
    total=0
    counts.each do |name,n|
      restriction=card_restriction(hero,name)
      errors << restriction if restriction
      if !n.is_a?(Integer) || n<=0
        errors << "#{name} needs a positive whole number of copies"
        next
      end
      total+=n
      errors << "#{name} has #{n} copies (maximum 4)" if n>4 && !Duel::CARDS.dig(name,'unlimited')
    end
    if hero=='Anduin Lothar' && WARRIOR_TALENTS.values_at(*counts.keys).compact.uniq.size>1
      errors << 'Anduin Lothar can use only one talent specialization per deck'
    end
    errors << "Add #{60-total} more main-deck #{60-total==1 ? 'card' : 'cards'} to reach 60" if total<60 && !starter_list?(hero,counts)
    errors
  end
end
