module OutlandPowers
  FIRE_HERO_RACES = {"Phadalus the Enlightened"=> "Draenei", "Anchorite Kalinna"=> "Draenei", "Aleyah Dawnborn"=> "Blood Elf", "Daspien Bladedancer"=> "Blood Elf", "Moala Stonebinder"=> "Draenei", "Nathadan"=> "Blood Elf", "Raesa Morningstar"=> "Blood Elf", "Kana Nassis"=> "Draenei", "Ozzati"=> "Draenei", "Harrigan Soulsunder"=> "Blood Elf"}.freeze


  def store_ability_after_resolution(seat,name)
    grave=mine(seat)[:grave]
    if mine(seat)[:readiness_turn]==@turn && ability_card?(name) && grave.last==name
      grave.exile(grave.key(grave.last))
    end
  end

  def vengeance_damage(seat)
    victims=characters.select { |c| c.dig(:hero_combat_hit,seat)==@turn }
    hero_damage(seat,victims.map { |c| [c,1] }) unless victims.empty?
  end

  def can_activate_now?(unit)
    return false if unit[:no_powers]==@turn
    unit[:can_activate] || mine[:allies].any? { |a| a[:name]=='Breanna Greenmother' }
  end

  def quest_revealed(seat,name,cards)
    if Duel::CARDS.dig(name,'type')=='quest'
      cards.count('Jubilee Arcspark').times { battle_trigger(seat,'Jubilee Arcspark') }
    end
  end

  def grave_combo?(seat,name)
    Duel::CARDS[name]['combo'] || portal_attachments(seat,'Filthy Tricks').any?
  end

  def portal_power_options(a,p,seat)
    budget=funds(seat)
    targets=->(kind) { spell_targets({'target'=>kind},seat) }
    pairs=->(left,right) { left.product(right).map { |pair| pair.join('~') } }
    case a[:name]
    when 'Seal of Blood' then targets.call('character') if budget>=1
    when 'Seal of Vengeance' then [nil] if budget>=1
    when 'Jar Soul' then [nil]
    when "Faith Healer's Boots" then targets.call('buried ally') if a[:ready] && p[:hero_healed_turn]==@turn
    when 'Molten Armor'
      keys=p[:grave].filter_map { |n| p[:grave].key(n) if ability_card?(n) }
      keys.product(spell_targets({'target'=>'attacker'},seat)).map { |pair| pair.join('~') } if budget>=1
    when 'Reaver of the Infinites' then [nil] if a[:ready] && budget>=15
    when 'Krenig Soulguard'
      pairs.call(%w[destroy return],targets.call('ability permanent')) if budget>=3 && a[:indestructible]!=@turn
    when 'Narmak Doomratchet'
      pairs.call((0..[p[:hero][:hp]-p[:hero][:damage],0].max).to_a,targets.call('ally')) if a[:ready] && can_activate_now?(a)
    when 'Prophet Velen',"Lor'themar Theron"
      velen=a[:name]=='Prophet Velen'
      race=velen ? 'Draenei' : 'Blood Elf'
      sources=field(seat).select { |unit| unit[:ready] && (Duel::CARDS.dig(unit[:name],'traits').to_s.include?(race) || FIRE_HERO_RACES[unit[:name]]==race) }.map { |unit| unit[:id] }
      options=velen ? targets.call('opposing character').product(field(seat).map { |u| u[:id] }).map { |pair| pair.join(':') } : targets.call('ability link')
      pairs.call(sources,options)
    when 'Gahrunt Foulfang'
      targets.call('friendly ally') if p[:grave].count { |n| Duel::CARDS[n]['type']=='ally' }>=3
    when 'Mustang Sally'
      victims=p[:allies].reject { |u| u==a || u[:indestructible]==@turn }.map { |u| u[:id] }
      pairs.call(victims,targets.call('ally').select { |id| Duel::CARDS[printed_name(find(id))]['cost']<=4 }) if budget>=4
    when "Spellbreaker's Buckler",'Elemental Focus Band','Serpentcrest Life-Staff'
      staff=a[:name]=='Serpentcrest Life-Staff'
      buckler=a[:name]=="Spellbreaker's Buckler"
      return [] unless budget>=1 && (staff || a[:ready])
      cards=p[:hand].uniq.select { |n| staff || (buckler ? %w[item armor weapon].include?(Duel::CARDS[n]['type']) : ability_card?(n)) }
      pairs.call(cards,targets.call(buckler ? 'ability link' : 'character'))
    when "Warp Splinter's Thorn"
      daggers=p[:weapons].select { |w| Array(Duel::CARDS[w[:name]]['search_tags']).include?('Dagger') }
      pairs.call(daggers.map { |w| w[:id] },targets.call('ally')) if budget>=1
    else super
    end
  end

  def portal_target_argument(op,name,argument)
    if op=='invoke' && argument.to_s.include?('~')
      return argument.split('~',2).last
    end
    super
  end

  def pay_additional_power(key,choice)
    a=portal_permanent(key)
    name=a[:name]
    cost,target=choice.to_s.split('~',2)
    amount=case name
           when 'Seal of Blood','Seal of Vengeance','Jar Soul' then remove_attachment(a); name=='Jar Soul' ? 0 : 1
           when "Faith Healer's Boots" then a[:ready]=false; 0
           when 'Molten Armor'
             grave_key=cost
             mine[:grave].exile(grave_key)
             1
           when 'Reaver of the Infinites' then a[:ready]=false; 15
           when 'Krenig Soulguard' then sacrifice_ally(@actor,a); 3
           when 'Narmak Doomratchet' then a[:ready]=false; mine[:hero][:damage]+=cost.to_i; 0
           when 'Prophet Velen',"Lor'themar Theron" then find(cost)[:ready]=false; 0
           when 'Gahrunt Foulfang' then select_grave_cost(@actor,3,'ally'); 0
           when 'Mustang Sally' then sacrifice_ally(@actor,find(cost)); 4
           when "Spellbreaker's Buckler",'Elemental Focus Band','Serpentcrest Life-Staff'
             a[:ready]=false unless name=='Serpentcrest Life-Staff'
             mine[:grave]<<remove_from_hand(cost)
             1
           when "Warp Splinter's Thorn" then destroy_equipment(cost); 1
           else return super
           end
    mine[:spent]+=amount
    ["#{name}~#{key}",choice]
  end

  def resolve_additional_power(seat,origin,choice)
    name=origin.split('~').first
    cost,target=choice.to_s.split('~',2)
    case name
    when 'Seal of Blood' then hero_damage(seat,[[find(choice),2],[mine(seat)[:hero],1]]) if find(choice)
    when 'Seal of Vengeance' then vengeance_damage(seat)
    when 'Jar Soul' then mine(seat)[:jar_discount]=mine(seat).fetch(:jar_discount,0)+2
    when "Faith Healer's Boots"
      p=mine(seat)
      card=p[:grave].take(choice)
      p[:hand]<<card if card
    when 'Molten Armor' then hero_damage(seat,[[find(target),1]]) if @combat && @combat.last==mine(seat)[:hero][:id] && find(target)
    when 'Reaver of the Infinites' then
      @strike_bonus[seat]=@strike_bonus.fetch(seat,0)+1_000_001
      mine(seat)[:hero][:atk]+=1_000_001
    when 'Krenig Soulguard'
      cost=='destroy' ? destroy_ability(target) : return_ability_to_hand(target) if portal_permanent(target)
    when 'Narmak Doomratchet' then ally_damage(seat,[[find(target),cost.to_i]]) if find(target)
    when 'Prophet Velen'
      foe,friend=target.split(':').map { |id| find(id) unless protected_target?(seat,id) }
      ally_damage(seat,[[foe,1]]) if foe
      heal(friend,1) if friend
    when "Lor'themar Theron","Spellbreaker's Buckler" then interrupt_link(target)
    when 'Gahrunt Foulfang' then grant_turn_keywords(find(choice),['Ferocity']) if mine(seat)[:allies].include?(find(choice))
    when 'Mustang Sally' then destroy_ally(find(target)) if find(target) && Duel::CARDS[printed_name(find(target))]['cost']<=4
    when 'Elemental Focus Band',"Warp Splinter's Thorn" then hero_damage(seat,[[find(target),2]]) if find(target)
    when 'Serpentcrest Life-Staff' then heal(find(target),2) if find(target)
    else super
    end
  end


  def outland_life_arc(seat,ids,hero_source)
    first,second=ids.split(':').map { |key| find(key) }
    return unless mine(seat)[:allies].include?(first)
    before=first[:damage]
    heal(first,before)
    amount=before-first[:damage]
    if mine(1-seat)[:allies].include?(second) && amount.positive?
      damage([[second,amount]],source_seat:seat,hero_source:hero_source)
    end
  end

  def outland_targets(name, seat)
    case name
    when 'Sal Grimstalker','Uglund Duskrider',"Rek'gar" then spell_targets({'target'=>'character'},seat)
    when 'Pact of Shadow' then portal_attachments(seat,'Pact of Shadow').any? ? spell_targets({'target'=>'character'},seat) : []
    when 'Morlug Soulslaver' then spell_targets({'target'=>'hero'},seat)
    when 'Exodar Peacekeepers', 'Erytheis' then spell_targets({'target'=>'character'},seat)
    when 'Trogun Smith' then spell_targets({'target'=>'armor'},seat)
    when 'Vindicator Borovon', "Ez'trin", 'Jon Reaver'
      @players.flat_map do |player|
        pool = name == 'Vindicator Borovon' ? equipment(player) : player[:weapons]
        pool.select { |item| equipment_targetable?(item,seat) }.map { |item| item[:id] }
      end
    when 'Broan Charges-the-Fight'
      spell_targets({'target'=>'ally'},seat).select { |id| Duel::CARDS[printed_name(find(id))]['cost'] <= 2 }
    when 'Sun-Gilded Shouldercaps' then spell_targets({'target'=>'ally'},seat)
    when 'Tez Tez the Patchmonger' then spell_targets({'target'=>'opposing ally'},seat)
    when 'Garell Strout' then spell_targets({'target'=>'hero'},seat) & [mine(1-seat)[:hero][:id]]
    end
  end

  def resolve_battle_trigger(seat,name,detail)
    player = mine(seat)
    targets = outland_targets(name,seat)
    return if targets && !targets.include?(detail)
    case name
    when 'Sunfury Bow of the Phoenix' then player[:hero][:bow_range]=true if @combat
    when 'Telescopic Sharprifle' then grant_turn_keywords(player[:hero],['Long-Range'])
    when 'Vorden the Shadowbringer'
      portal_choices(name,seat,player[:allies].map { |a| a[:id] }) do |ids|
        count=ids.count do |key|
          destroy_ally(find(key))
          !find(key)
        end
        opposing=mine(1-seat)[:allies].map { |a| a[:id] }
        select_exact(seat,name,opposing,[count,opposing.size].min) { |chosen| chosen.each { |key| destroy_ally(find(key)) } }
      end
    when 'Jubilee Arcspark' then draw_one(seat)
    when 'Cul Rendhoof'
      if (card=player[:grave].take(detail))
        player[:resources].insert(player[:spent],card)
        player[:spent]+=1
      end
    when "Gor'gar"
      card_decision(seat,name,['Return ally'],optional:true) do
        if (card=player[:grave].take(detail))
          resolve(['play',seat,card,nil])
          player[:allies].last[:ankh_used]=true
        end
      end
    when 'Corpse Run'
      owner,key=detail
      card_decision(seat,name,['Return at end of turn'],optional:true) { (player[:corpse_runs] ||= []) << [owner,key] }
    when 'corpse return'
      owner,key=detail
      card=mine(owner)[:grave].take(key)
      mine(owner)[:hand]<<card if card
    when 'death coil return'
      controller,owner,card=detail
      exile=mine(owner)[:grave].exiled
      if (i=exile.index { |entry| entry.equal?(card) })
        resolve(['play',controller,exile.delete_at(i),nil])
        ally=mine(controller)[:allies].last
        ally[:owner]=owner
        hero_damage(seat,[[ally,2]])
      end
    when 'Seal of Vengeance' then vengeance_damage(seat)
    when 'Seal of Blood' then hero_damage(seat,[[find(detail),2],[player[:hero],1]].select { |target,_| target })
    when 'Najan Spiritbinder'
      card_decision(seat,name,['Destroy ability'],optional:true) { destroy_ability(detail) if portal_permanent(detail) }
    when 'Unstable Affliction' then hero_damage(seat,[[find(detail),4]]) if find(detail)
    when 'Pact of Shadow' then hero_damage(seat,[[find(detail),3]]) if find(detail)
    when 'Pact of Shadow' then hero_damage(seat,[[find(detail),3]]) if find(detail)
    when 'Misdirection'
      card_decision(seat,name,player[:allies].map { |a| a[:id] }) { |key| (player[:misdirection] ||= {})[key]=@turn }
    when 'Blessing of Divinity' then heal(find(detail),1) if find(detail)
    when 'Anesthetic Poison'
      victim=@players.index { |pl| [pl[:hero],*pl[:allies]].include?(find(detail)) }
      choose_discards(victim,1) if victim
    when 'Earth Shield'
      shield=portal_permanent(detail)
      if shield && shield.fetch(:counters,4)>0
        shield[:counters]=shield.fetch(:counters,4)-1
        heal(player[:hero],3)
        destroy_ability(detail) if shield[:counters]==0
      end
    when 'Shamanistic Rage'
      card_decision(seat,name,(0..[detail,player[:spent]].min).map(&:to_s)) { |n| player[:spent]-=n.to_i }
    when 'Abacus of Violent Odds'
      if @rng.rand(2).zero?
        end_combat
      else
        mine(seat)[:abacus_ready]=true
      end
    when 'abacus end'
      p[:hero][:ready]=true
      p[:weapons].each { |w| w[:ready]=true }
      p.delete(:abacus_ready)
    when 'Ringo' 
    when 'Ringo' then draw_one(seat)
    when 'Tremor Totem'
      hosts=field(seat).map { |unit| unit[:id] }
      options=@attachments.select { |a| hosts.include?(a[:host]) }.map { |a| a[:id] }
      portal_choices(name,seat,options) { |chosen| chosen.each { |key| destroy_ability(key) } }
    when 'Sal Grimstalker','Uglund Duskrider' then grant_turn_keywords(find(detail),['Stealth'])
    when "Rek'gar",'Morlug Soulslaver' then ally_damage(seat,[[find(detail),1]])
    when 'Shadowfiend'
      if (ally=find(detail))
        controller=@players.index { |pl| pl[:allies].include?(ally) }
        mine(controller)[:allies].delete(ally)
        mine(ally.fetch(:owner,controller))[:hand] << printed_name(ally)
      end
    when 'One-Thousand-Battles'
      card_decision(1-seat,name,['Cannot attack','Must attack']) do |pick|
        ally=find(detail)
        pick=='Cannot attack' ? ally[:frozen]=true : ally[:must_attack]=@turn if ally
      end
    when 'Shawn of the Dead'
      grave=mine(1-seat)[:grave]
      choices=grave.uniq.select { |n| Duel::CARDS[n]['type']=='ally' }
      card_decision(seat,name,choices,optional:true) do |pick|
        grave.delete_at(grave.index(pick))
        resolve(['play',seat,pick,nil])
        player[:allies].last[:owner]=1-seat
      end
    when 'Chen Stormstout'
      @log << 'I bring PANDA-MONIUM!'
      mine(1-seat)[:allies].each { |a| a[:frozen]=true }
    when 'Call of the Wild' then hero_damage(seat,[[find(detail),1]]) if find(detail)
    when 'Vampiric Touch','Shadowfiend resource' then player[:spent]=[0,player[:spent]-1].max
    when 'Rampage'
      source=portal_permanent(detail)
      source[:counters]=source.fetch(:counters,0)+1 if source
    when 'Soulshatter' then mine(1-seat)[:allies].each { |a| a[:ready]=false }
    when 'return prowl'
      return_ability_to_hand(detail) if @attachments.any? { |a| a[:id]==detail }
    when 'Exodar Peacekeepers' then heal(find(detail),player[:allies].count { |a| a[:name]==name })
    when 'Izza Spindleflame', 'Silvermoon Sentinels'
      amount = name=='Izza Spindleflame' ? 1 : player[:allies].count { |a| a[:name]==name }
      ally_damage(seat,@players.map { |p| [p[:hero],amount] })
    when 'Garell Strout', 'Erytheis' then ally_damage(seat,[[find(detail),name=='Erytheis' ? 1 : 2]])
    when 'Kulvo Jadefist'
      if (ally=find(detail))
        ally[:atk] -= 2
        ally[:turn_bonus] = ally.fetch(:turn_bonus,0)-2
        ally[:hp] -= 2
        ally[:turn_health] = ally.fetch(:turn_health,0)-2
      end
    when 'Tinkmaster Overspark', 'Lessa the Awakener'
      options = player[:grave].uniq.select do |entry|
        card = Duel::CARDS.fetch(entry)
        name=='Tinkmaster Overspark' ? %w[armor item weapon].include?(card['type']) : card['type']=='ally' && card['cost']<=2
      end
      card_decision(seat,name,options,optional:true) do |entry|
        player[:grave].delete_at(player[:grave].index(entry))
        resolve(['play',seat,entry,nil])
      end
    when 'Trogun Smith', "Ez'trin", 'Sun-Gilded Shouldercaps', 'Broan Charges-the-Fight', 'Vindicator Borovon', 'Jon Reaver'
      card_decision(seat,name,['Use power'],optional:true) do
        if ['Jon Reaver','Vindicator Borovon'].include?(name)
          destroy_equipment(detail)
        else
          portal_permanent(detail)[:ready] = name=='Broan Charges-the-Fight'
        end
      end
    when 'Pauldrons of the Crimson Flight'
      card_decision(seat,name,player[:armor].map { |a| a[:id] }) { |id| portal_permanent(id)[:ready]=true }
    when 'Predatory Gloves'
      opponent = mine(1-seat)
      if opponent[:hand].empty?
        draw_one(seat)
      else
        card_decision(1-seat,'Predatory Gloves · Discard a card',opponent[:hand].uniq) do |chosen|
          opponent[:grave] << opponent[:hand].delete_at(opponent[:hand].index(chosen))
          draw_one(seat)
        end
      end
    when 'Celee Cogfreeze'
      card_decision(seat,name,['Draw and discard'],optional:true) do
        draw_one(seat)
        choose_discards(seat,1) unless @result
      end
    when "E'sad"
      opponent=mine(1-seat)
      card=opponent[:deck].pop
      opponent[:resources] << String.new(card) if card
    when 'Tez Tez the Patchmonger'
      target=find(detail)
      target[:atk] -= 3
      target[:turn_bonus] = target.fetch(:turn_bonus,0)-3
    when 'Fire Elemental Totem' then resolve(['play',seat,'Fire Elemental',nil])
    when 'Greatsword of Forlorn Visions'
      player[:armor].each { |armor| armor[:def_counters] = armor.fetch(:def_counters,0)+1 }
    when 'Sonic Spear'
      card_decision(1-seat,name,equipment(mine(1-seat)).map { |e| e[:id] }) { |id| destroy_equipment(id) }
    when 'Sword of a Thousand Truths'
      opponent=mine(1-seat)
      opponent[:hand].shift(opponent[:hand].size).each { |card| opponent[:grave] << card }
    else super
    end
  end

  def enqueue_tick(event)
    return super unless event[:link].first=='outland timing'
    @waiting_ticks.delete(event)
    _,seat,name,source = event[:link]
    targets = outland_targets(name,seat)
    if targets && targets.size>1
      card_decision(seat,"#{name} · Choose a target",targets) do |target|
        @chain << ['battle trigger',seat,name,target,nil,source]
        continue_triggers
      end
    elsif !targets || targets.any?
      @chain << ['battle trigger',seat,name,targets ? targets.first : source,nil,source]
    end
  end
end
