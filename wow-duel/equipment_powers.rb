module EquipmentPowers
  def equipment(player) = player[:armor] + player[:weapons] + player[:items]

  def melee_weapon(player) = player[:weapons].find { |w| Duel::CARDS[w[:name]]['slot']!='Ranged' }

  def strike_options(seat)
    p = mine(seat)
    return [] if p[:fang_turn] == @turn
    used=@combat ? Array(@strike_weapons&.dig(seat)) : []
    p[:weapons].select { |w| (used.empty? || (dual_wield?(p) && used.size==1 && Duel::CARDS[w[:name]]['slot']!='Ranged' && !used.include?(w))) && w[:ready] && funds(seat)>=strike_cost(p,w) }
  end

  def equipment_conflict(p)
    limited=equipment(p).reject { |e| ['Hearthstone','Noggenfogger Elixir','Major Healing Potion'].include?(e[:name]) }
    limited.group_by { |item| Duel::CARDS[item[:name]].fetch('slot','Melee') }.each_value do |group|
      if dual_wield?(p) && group.all? { |e| p[:weapons].include?(e) && Duel::CARDS[e[:name]]['slot']!='Ranged' && !Duel::CARDS[e[:name]]['two_handed'] }
        off=equipment(p).find { |e| Duel::CARDS[e[:name]]['slot']=='Off-Hand' }
        return group+[off] if group.size>=2 && off
        next if group.size<=2
      end
      return group if group.size>Duel::CARDS[group.first[:name]].fetch('limit',1)
    end
    shield = equipment(p).find { |a| Duel::CARDS[a[:name]]['slot']=='Off-Hand' }
    two = p[:weapons].find { |w| Duel::CARDS[w[:name]]['two_handed'] }
    shield && two ? [shield,two] : []
  end

  def equipment_moves
    equipment(mine).flat_map do |item|
      if item[:name]=='Wall of the Dead'
        next spell_targets({'target'=>'buried ally'},@actor).map { |key| "add bone|#{item[:id]}|#{key}" }
      end
      next [] if item[:name]=='Mana-Etched Pantaloons' && mine[:hand].size<7
      power = Duel::CARDS[item[:name]]['equipment_power']
      next [] unless power && funds(@actor)>=power['cost']
      next [] if ['Hypnotic Blade','Piccolo of the Flaming Fire'].include?(item[:name]) && @actor!=@active
      next [] if ['exhaust','both','exhaust sacrifice'].include?(power['method']) && !item[:ready]
      next [] if %w[hero both].include?(power['method']) && !mine[:hero][:ready]
      spell_targets(power,@actor).map { |id| ['use equipment',item[:id],id].compact.join('|') }
    end
  end

  def pay_equipment(item)
    power = Duel::CARDS[item[:name]].fetch('equipment_power')
    mine[:spent] += power['cost']
    if power['method']=='return'
      mine[:items].delete(item)
      mine(item.fetch(:previous_controller,@actor))[:hand] << item[:name]
    end
    if power['method']=='remove'
      mine[:armor].delete(item)
      mine[:grave].exiled << item[:name]
    end
    item[:ready] = false if ['exhaust','both','exhaust sacrifice'].include?(power['method'])
    destroy_equipment(item[:id]) if power['method'].include?('sacrifice')
    mine[:hero][:ready] = false if %w[hero both].include?(power['method'])
  end

  def resolve_equipment(seat,source,id)
    name,key = source.split('~')
    p = mine(seat)
    power = Duel::CARDS[name].fetch('equipment_power')
    return unless power['effect']=='stormhammer' || spell_targets(power,seat).include?(id)
    case power['effect']
    when 'inspect and exile'
      owner=id=='P1' ? 0 : 1
      deck=mine(owner)[:deck]
      if (top=deck.last)
        @log << "#{name} reveals #{top}."
        card_decision(seat,name,['Remove from game'],optional:true) { mine(owner)[:grave].exiled << deck.pop }
      end
    when 'stormhammer'
      units=id.split(':').filter_map { |target| find(target) unless protected_target?(seat,target) }
      hero_damage(seat,units.map { |unit| [unit,1] }) if units.any?
    when 'staff discount' then p[:staff_discounts]=p.fetch(:staff_discounts,0)+1
    when 'ranged ping' then hero_damage(seat,[[find(id),ranged_damage(seat,1)]])
    when 'sharprifle'
      weapon=portal_permanent(key)
      weapon[:sharprifle_turn]=@turn if weapon
    when 'ready ally' then find(id)[:ready]=true
    when 'hero stealth' then grant_turn_keywords(p[:hero],['Stealth'])
    when 'discount two' then p[:card_discount]=p.fetch(:card_discount,0)+2
    when 'reduce attack two'
      target = find(id)
      target[:atk] -= 2
      target[:turn_bonus] = target.fetch(:turn_bonus,0)-2
    when 'replace deck'
      p[:grave].exiled.concat(p[:deck])
      p[:deck] = p[:grave].map { |entry| String.new(entry) }.shuffle(random:@rng)
      p[:grave].clear
    when 'ability discount'
      p[:cuffs_discount] = (p[:cuffs_turn]==@turn ? p.fetch(:cuffs_discount,0) : 0)+1
      p[:cuffs_turn] = @turn
    when 'heal hero' then heal(p[:hero],5)
    when 'nature burst' then hero_damage(seat,characters.map { |c| [c,1] })
    when 'destroy ally' then destroy_ally(find(id))
    when 'interrupt' then interrupt_link(id)
    when 'destroy force','destroy object'
      other = power['effect']=='destroy force' ? 'The Unstoppable Force' : 'The Immovable Object'
      @players.flat_map { |pl| equipment(pl) }.select { |e| e[:name]==other }.each { |e| destroy_equipment(e[:id]) }
    when 'reattach' then move_attachment(seat,id)
    when 'eye flame' then hero_damage(seat,[[find(id),1]]) if p[:fire_turn]==@turn
    when 'elixir' then roll_elixir(seat)
    when 'inspect ability' then inspect_top_ability(seat)
    when 'suspend hand'
      return if p[:hand].empty?
      @serial += 1
      (@suspended_hands ||= []) << {seat:seat,id:"R#{@serial}",cards:p[:hand].dup}
      p[:hand].clear
    when 'peasants' then 3.times { resolve(['play',seat,'Peasant',nil]) }
    when 'heal hand' then heal(p[:hero],p[:hand].size)
    when 'exhaust all' then characters.each { |c| c[:ready] = false }
    when 'ready arms'
      p[:hero][:ready] = true
      melee_weapon(p)[:ready] = true if melee_weapon(p)
    when 'draw' then draw_one(seat)
    when 'discard one' then choose_discards(id=='P1' ? 0 : 1,1)
    when 'heal 2','heal 3' then heal(find(id),power['effect'][-1].to_i)
    when 'damage 1','damage 2','damage 3' then hero_damage(seat,[[find(id),power['effect'][-1].to_i]])
    when 'grow'
      w = p[:weapons].find { |item| item[:id]==key }
      w[:growth] = w.fetch(:growth,0)+1 if w
    end
  end

  def ranged_damage(seat,base)
    return base if base.zero?
    base + @attachments.count { |a| a[:owner]==seat && a[:name]=='Aspect of the Hawk' }
  end

  def combat_amount(seat,source,amount)
    if source==mine(seat)[:hero] && @combat&.first==source[:id]
      amount+=portal_attachments(seat,'Berserker Rage').size*(source[:damage]/5)
    end
    w = @striking[seat]
    if source.equal?(mine(seat)[:hero]) && w && Duel::CARDS[w[:name]]['slot']=='Ranged'
      ranged_damage(seat,amount)
    else
      amount
    end
  end

  def strike_cost(player,weapon)
    discount = Duel::CARDS[weapon[:name]]['slot']=='Ranged' ? 0 : player.fetch(:strike_discount,0)
    if Array(Duel::CARDS[weapon[:name]]['search_tags']).include?('Sword')
      discount += 2*player[:weapons].count { |w| !w.equal?(weapon) && w[:name]=="Latro's Shifting Sword" }
    end
    discount += player[:allies].count { |a| a[:name]=='Andiss Butcherson' }
    discount += player[:items].count { |a| a[:name]=='Band of the Ranger-General' } * player[:weapons].size
    discount += player[:armor].count { |a| a[:name]=='Warpwood Binding' } if Duel::CARDS[weapon[:name]]['slot']=='Ranged'
    discount += 2 if weapon[:name]=='Hammer of the Grand Crusader' && player[:hero][:damage].zero?
    discount += weapon.fetch(:stellaris_discount,0)
    discount += weapon.fetch(:twig_discount,0) if weapon[:discount_turn]==@turn
    discount += player[:armor].count { |a| a[:name]=='Edgemaster’s Handguards' }
    opponent = mine(1-@players.index(player))
    discount += player[:allies].count { |a| a[:name]=='Margaret Fowl' } - opponent[:allies].count { |a| a[:name]=='Margaret Fowl' }
    discount += 3 if weapon[:name]=='Hellreaver' && @combat && @combat.last==player[:hero][:id]
    [0,Duel::CARDS[weapon[:name]]['strike']-discount].max
  end

  def weapon_attack(player,weapon)
    atk = weapon.fetch(:girdle,0) + Duel::CARDS[weapon[:name]]['attack'] + player.fetch(:weapon_boost,0) + weapon.fetch(:growth,0) + weapon.fetch(:strength,0)
    atk += 2*@attachments.count { |a| a[:name]=='Rockbiter Weapon' && a[:host]==weapon[:id] }
    atk += 2*portal_attachments(@players.index(player),'Strength of Arms').size
    atk += 2 if weapon[:name]=='Hammer of the Grand Crusader' && player[:hero][:damage].zero?
    atk += portal_attachments(@players.index(player),'Surprise Attacks').size unless Duel::CARDS[weapon[:name]]['slot']=='Ranged'
    atk += player[:armor].count { |a| a[:name]=='Gauntlets of Vindication' } unless Duel::CARDS[weapon[:name]]['slot']=='Ranged'
    atk += 3*player[:armor].count { |a| a[:name]=='Doomplate Legguards' } if equipment(player).size>=5
    atk += player.fetch(:ranged_bonus,0) if Duel::CARDS[weapon[:name]]['slot']=='Ranged'
    atk += player[:armor].sum { |a| Duel::CARDS[a[:name]].fetch('weapon_attack',0) }
    if weapon[:name]=='Heartseeker' && @combat && @combat.first==player[:hero][:id] && find(@combat.last)&.dig(:damaged_turn)==@turn
      atk += 2
    end
    if weapon[:name]=='Barman Shanker' && @combat && @combat.first==player[:hero][:id]
      target = find(@combat.last)
      atk += 2 if target && !target[:ready]
    end
    atk
  end

  def armor_triggers(step,seat)
    equipment(mine(seat)).filter_map do |a|
      name = a[:name]
      fires = case name
              when 'Argent Crusader' then step==:ready && seat==@active
              when 'Lei of Lilies' then step==:ready && seat==@active && mine(seat)[:hand].size>=4
              when 'Bad Mojo Mask' then step==:ready
              when 'Skullflame Shield','Truesilver Breastplate'
                step==:defend && @combat.last==mine(seat)[:hero][:id]
              end
      {id:a[:id],link:['armor trigger',seat,name,nil]} if fires
    end
  end
end
