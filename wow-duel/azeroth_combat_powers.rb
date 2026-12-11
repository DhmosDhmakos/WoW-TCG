module AzerothCombatPowers
  def attack_tax(attacker, seat)
    return 0 if attacker.equal?(mine(seat)[:hero])
    mine(1-seat)[:allies].count { |a| a[:name]=='Grace of Air Totem' } + @attachments.count { |a| a[:owner]!=seat && a[:name]=='Winter’s Grasp' }
  end

  def additional_power_moves
    p = mine
    available = funds(@actor)
    moves = []
    p[:allies].each do |ally|
      active = ally[:ready] && can_activate_now?(ally)
      choices = case ally[:name]
                when 'Nightbloom' then active && available>=1 ? [nil] : []
                when 'Gellrin of the Gallows' then %w[P1 P2]
                when 'Leeroy Jenkins' then [nil]
                when 'Saltwater Snapjaw' then available >= 3 ? [nil] : []
                when 'Fianna Spellbinder' then available >= 1 ? [nil] : []
                when 'Chromie' then active ? [nil] : []
                when 'Panax the Unstable' then ally[:indestructible]==@turn ? [] : (0..available).to_a
                when 'Lorekeeper Darian','Seva Shadowdancer'
                  next unless active
                  targets = ally[:name]=='Lorekeeper Darian' ? %w[P1 P2] : characters.map { |c| c[:id] }
                  targets.product((0..available).to_a).map { |pair| pair.join(':') }
                when 'Bizzik Sparkcog','Mezzik Darkspark','Besh’iah'
                  next unless active || ally[:name]=='Besh’iah'
                  sacrifices = p[:allies].reject { |c| c[:indestructible]==@turn }.map { |a| a[:id] }
                  case ally[:name]
                  when 'Bizzik Sparkcog' then sacrifices
                  when 'Mezzik Darkspark' then sacrifices.product(characters.map { |a| a[:id] }).map { |pair| pair.join(':') }
                  else sacrifices.product(spell_targets({'target'=>'ability permanent'},@actor)).map { |pair| pair.join(':') }
                  end
                else next
                end
      choices.each { |target| moves << ['invoke',ally[:id],target].compact.join('|') }
    end
    if p[:hero][:ready]
      @attachments.each { |a| moves << "invoke|#{a[:id]}" if a[:owner]==@actor && a[:name]=='Ghost Wolf' }
    end
    @attachments.each do |a|
      if a[:name]=='Blessing of Wisdom'
        host=field(@actor).find { |c| c[:id]==a[:host] }
        moves << "invoke|#{a[:id]}" if host && !host[:printed_name] && host[:ready] && (host.equal?(p[:hero]) || can_activate_now?(host))
      elsif ['Seal of Light','Seal of Wisdom'].include?(a[:name]) && a[:owner]==@actor && available>=1
        moves << "invoke|#{a[:id]}"
      end
    end
    moves
  end

  def sacrifice_ally(seat, ally)
    destroy_ally(ally) if mine(seat)[:allies].include?(ally)
  end

  def pay_additional_power(key, choice)
    source = find(key) || @attachments.find { |a| a[:id]==key }
    name = source[:name]
    first,second = choice.to_s.split(':')
    case name
    when 'Nightbloom'
      source[:ready] = false
      mine[:spent] += 1
    when 'Gellrin of the Gallows' then mine[:allies].delete(source)
    when 'Blessing of Wisdom' then find(source[:host])[:ready]=false
    when 'Seal of Light','Seal of Wisdom'
      remove_attachment(source)
      mine[:spent] += 1
    when 'Ghost Wolf' then mine[:hero][:ready] = false
    when 'Fianna Spellbinder','Chromie'
      mine[:spent] += 1 if name=='Fianna Spellbinder'
      mine[:allies].delete(source)
    when 'Saltwater Snapjaw' then mine[:spent] += 3
    when 'Panax the Unstable'
      mine[:spent] += first.to_i
      sacrifice_ally(@actor,source)
    when 'Lorekeeper Darian','Seva Shadowdancer'
      mine[:spent] += second.to_i
      source[:ready] = false
    when 'Bizzik Sparkcog','Mezzik Darkspark','Besh’iah'
      source[:ready] = false unless name=='Besh’iah'
      sacrificed = find(first)
      choice = "#{second}:#{sacrificed[:atk]}"
      sacrifice_ally(@actor,sacrificed)
    end
    ["#{name}~#{key}",choice]
  end

  def resolve_additional_power(seat, origin, choice)
    name,key = origin.split('~')
    first,second = choice.to_s.split(':')
    source = find(key)
    case name
    when 'Nightbloom'
      card_decision(seat,'Nightbloom · Place a face-down resource?',mine(seat)[:hand].uniq,optional:true) do |card|
        mine(seat)[:hand].delete_at(mine(seat)[:hand].index(card))
        mine(seat)[:resources].unshift(String.new(card))
        mine(seat)[:spent] += 1
      end
    when 'Gellrin of the Gallows'
      owner = first=='P1' ? 0 : 1
      quests=mine(owner)[:quests]
      card_decision(owner,'Choose a quest to turn face down',quests.uniq) { |quest| quests.delete_at(quests.index(quest)) }
    when 'Seal of Wisdom','Blessing of Wisdom' then draw_one(seat)
    when 'Seal of Light' then heal(mine(seat)[:hero],4)
    when 'Ghost Wolf'
      end_combat if @combat && @combat.last==mine(seat)[:hero][:id] && mine(1-seat)[:allies].include?(find(@combat.first))
    when 'Leeroy Jenkins'
      if source && !source[:keys].include?('Ferocity')
        (source[:temporary_keys] ||= []) << 'Ferocity'
        source[:keys] << 'Ferocity'
      end
    when 'Chromie' then (@extra_turns ||= []) << seat
    when 'Fianna Spellbinder' then @no_draw_turn = @turn
    when 'Saltwater Snapjaw' then source[:prevent_damage] = true if source
    when 'Panax the Unstable'
      ally_damage(seat,@players.flat_map { |p| p[:allies].map { |a| [a,first.to_i] } })
    when 'Lorekeeper Darian'
      player = mine(first=='P1' ? 0 : 1)
      player[:deck].pop(second.to_i).reverse_each { |card| player[:grave] << card }
    when 'Seva Shadowdancer' then heal(find(first),second.to_i) if find(first)
    when 'Bizzik Sparkcog' then draw_one(seat)
    when 'Mezzik Darkspark' then ally_damage(seat,[[find(first),second.to_i]]) if find(first)
    when 'Besh’iah'
      destroy_ability(first)
    end
  end
end
