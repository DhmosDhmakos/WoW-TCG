module OngoingTriggers
  def card_decision(seat,prompt,options,optional:false,&apply)
    return if options.empty?
    resume,priority = @phase,@actor
    @phase,@actor = :card_choice,seat
    @card_choice = {
      resume:resume, priority:priority, prompt:prompt, options:optional ? options+['Decline'] : options,
      apply: ->(value) { apply.call(value) unless optional && value=='Decline' }
    }
  end

  def offer_payment(seat,name,amount,&effect)
    return if funds(seat)<amount
    card_decision(seat,name,["Pay #{amount}"],optional:true) do
      mine(seat)[:spent] += amount
      effect.call
    end
  end

  def return_allies(seat,count)
    p = mine(seat)
    return if count.zero? || p[:allies].empty?
    card_decision(seat,"Psychic Scream · Choose an ally to return (#{count} remaining)",p[:allies].map { |a| a[:id] }) do |id|
      ally = find(id)
      p[:allies].delete(ally)
      mine(ally.fetch(:owner,seat))[:hand] << printed_name(ally)
      return_allies(seat,count-1)
    end
  end

  def inspect_top_ability(seat)
    p = mine(seat)
    card = p[:deck].last
    return unless card
    ability = ability_card?(card)
    options = ability ? ['Leave on top','Reveal and take'] : ['Leave on top']
    card_decision(seat,"Gift of the Elven Magi · #{card}",options) do |choice|
      if choice=='Reveal and take'
        @log << "P#{seat+1} reveals #{card}."
        p[:hand] << p[:deck].pop
      end
    end
  end

  def strike_triggers(seat,weapon)
    p = mine(seat)
    weapon.delete(:stellaris_discount)
    battle_trigger(seat,weapon[:name]) if weapon[:name]=='Sunfury Bow of the Phoenix'
    if weapon[:name]=='Telescopic Sharprifle' && weapon[:sharprifle_turn]==@turn
      battle_trigger(seat,'Telescopic Sharprifle')
    end
    battle_trigger(seat,weapon[:name]) if weapon[:name]=='Thunderfury, Blessed Blade of the Windseeker'
    if p[:rapid_turn]==@turn && Duel::CARDS[weapon[:name]]['slot']=='Ranged'
      p[:rapid_fires].times { @chain << ['ongoing trigger',seat,'Rapid Fire',weapon[:id]] }
    end
    if weapon[:strike_turn]!=@turn
      @attachments.select { |a| a[:host]==weapon[:id] && a[:name]=='Windfury Weapon' }.each do |a|
        @chain << ['ongoing trigger',a[:owner],a[:name],weapon[:id]]
      end
    end
    p[:armor].count { |a| a[:name]=='Wristguards of the True Flight' }.times { @chain << ['ranged strike',seat,nil,nil] }
    @attachments.count { |a| a[:host]==weapon[:id] && a[:name]=='Flametongue Weapon' }.times { battle_trigger(seat,'Flametongue Weapon',targets:characters.map { |c| c[:id] }) }
    weapon[:strike_turn]=@turn
  end

  def ongoing_combat_damage(seat,source,target,hero)
    p = mine(seat)
    if hero
      if target.equal?(mine(1-seat)[:hero])
        p[:armor].count { |e| e[:name]=="Mugger's Belt" }.times { battle_trigger(seat,"Mugger's Belt") }
        @attachments.count { |a| a[:owner]==seat && a[:name]=='Anger Management' }.times { battle_trigger(seat,'Anger Management') } if @striking[seat]
      end
      (target[:hero_combat_hit] ||= {})[seat]=@turn
      if @striking[seat]
        @attachments.select { |a| a[:owner]==seat && Duel::CARDS[a[:name]]['seal'] && a[:name]!='Seal of the Crusader' }.each do |a|
          @chain << ['ongoing trigger',seat,a[:name],target[:id]]
        end
      end
    end
    victim = 1-seat
    return unless target.equal?(mine(victim)[:hero])
    if forms(victim).any? { |a| Duel::CARDS[a[:name]]['form']=='Bear' }
      @attachments.select { |a| a[:owner]==victim && a[:name]=='Feral Rage' }.each do
        @chain << ['ongoing trigger',victim,'Feral Rage',nil]
      end
    end
    if !hero && source[:id]==@combat.first && mine(victim)[:armor].any? { |a| a[:name]=='Green Whelp Armor' }
      @chain << ['ongoing trigger',victim,'Green Whelp Armor',source[:id]]
    end
  end

  def ongoing_events(step,seat)
    events=talent_events(step,seat)+control_events(step,seat)+late_portal_events(step,seat)
    p=mine(seat)
    if seat==@active && step==:ready
      Array(p.delete(:death_coils)).each_with_index { |data,i| events << {id:"coil#{i}",link:['battle trigger',seat,'death coil return',data]} }
    end
    if step==:end && p[:abacus_ready]
      events << {id:'abacus',link:['battle trigger',seat,'abacus end',nil]}
    end
    if step==:end
      Array(p.delete(:corpse_runs)).each_with_index { |data,i| events << {id:"corpse#{i}",link:['battle trigger',seat,'corpse return',data]} }
      portal_attachments(seat,'Seal of Vengeance').each { |a| events << {id:a[:id],link:['battle trigger',seat,a[:name],nil]} }
    elsif step==:ready && seat!=@active
      portal_attachments(seat,'Misdirection').each { |a| events << {id:a[:id],link:['battle trigger',seat,a[:name],nil]} }
    end
    if seat==@active && step==:ready
      p[:grave].select { |n| n=='Wisp' }.each do |n|
        id=p[:grave].key(n)
        events << {id:id,link:['battle trigger',seat,'Wisp',id]}
      end
    elsif seat==@active && step==:end && p[:ability_turn]!=@turn
      p[:allies].select { |a| a[:name]=='Naolin Sunsurge' }.each { |a| events << {id:a[:id],link:['battle trigger',seat,a[:name],a[:id]]} }
    end
    @attachments.select { |a| a[:owner]==seat }.each do |a|
      due = case a[:name]
            when 'Spirit Bond' then step==:ready && seat==@active && mine(seat)[:allies].any? { |ally| Duel::CARDS[ally[:name]]['pet'] }
            when 'Bloodrage','Shadowmeld','Ice Block','Cyclone' then step==:ready && seat==@active
            when 'Blessing of Freedom' then step==:end
            when 'Mind-numbing Poison' then step==:ready && mine(@active)[:hero][:id]==a[:host]
            end
      events << {id:a[:id],link:['ongoing trigger',seat,a[:name],a[:id]]} if due
    end
    equipment(mine(seat)).each do |e|
      events << {id:e[:id],link:['battle trigger',seat,e[:name],nil]} if e[:name]=='Pauldrons of the Crimson Flight' && step==:end && seat==@active
      due=(step==:end && e[:name]=='Crown of Destruction') || (step==:ready && e[:name]=="Jin'do's Bag of Whammies")
      events << {id:e[:id],link:['ongoing trigger',seat,e[:name],@active]} if due
    end
    if step==:end && seat==@active
      sources = @attachments.select { |a| a[:owner]==seat && a[:name]=='Aspect of the Viper' }
      sources += mine(seat)[:items].select { |e| e[:name]=='Trance Stone' } unless @placed
      sources.each { |e| events << {id:e[:id],link:['ongoing trigger',seat,e[:name],nil]} }
    end
    if step==:ready && seat==@active
      mine(seat)[:armor].select { |a| a[:name]=='Horns of Eranikus' }.each do |a|
        events << {id:a[:id],link:['ongoing trigger',seat,a[:name],nil]}
      end
    end
    @attachments.each do |a|
      if step==:ready && a[:owner]==seat && a[:name]=='Crippling Poison'
        events << {id:a[:id],link:['battle trigger',seat,a[:name],a[:host]]}
      end
      next unless seat==@active && a[:owner]==seat
      case a[:name]
      when 'Curse of Agony','Track Humanoids' then next unless step==:ready
      when 'Rain of Fire' then next unless [:ready,:end].include?(step)
      else next
      end
      detail = [a[:id],a[:host],a.fetch(:agony,0),step].join(':')
      events << {id:a[:id],link:['ongoing trigger',seat,a[:name],detail]}
    end
    if step==:end
      Array(@suspended_hands).select { |h| h[:seat]==seat }.each do |h|
        events << {id:h[:id],link:['ongoing trigger',seat,'Illusionary Rod',h[:id]]}
      end
    end
    events
  end

  def resolve_ongoing_trigger(seat,name,detail)
    p = mine(seat)
    case name
    when 'The Cruel Hand of Timmy' then card_decision(1-seat,name,resource_ids(1-seat)) { |key| destroy_resource(key) }
    when 'Belt of the Archmage' then begin_reward(seat,name)
    when 'Aspect of the Viper' then card_decision(seat,name,['Ready all resources'],optional:true) { p[:spent]=0 }
    when 'Trance Stone' then draw_one(seat)
    when 'Spirit Bond'
      pets=p[:allies].select { |a| Duel::CARDS[a[:name]]['pet'] }
      ([p[:hero]]+pets).each { |c| heal(c,2) } unless pets.empty?
    when 'Bloodrage' then p[:hero][:damage]+=1; draw_one(seat)
    when 'Mind-numbing Poison' then mine(@active)[:spent]+=1 if funds(@active)>0
    when 'Ice Block','Blessing of Freedom','Shadowmeld','Cyclone'
      if (a=@attachments.find { |card| card[:id]==detail })
        a[:wind]=a.fetch(:wind,3)-1 if name=='Cyclone'
        remove_attachment(a) unless name=='Cyclone' && a[:wind]>0
      end
    when "Jin'do's Bag of Whammies" then [hand_limit(detail)-mine(detail)[:hand].size,0].max.times { draw_one(detail) }
    when 'Crown of Destruction'
      choices=(mine(detail)[:allies]+equipment(mine(detail))+@attachments.select { |a| a[:owner]==detail }).map { |a| a[:id] }
      card_decision(detail,name,choices) { |key| equipment_id?(key) ? destroy_equipment(key) : find(key) ? destroy_ally(find(key)) : destroy_ability(key) }
    when 'Infernal upkeep' then infernal_upkeep(seat,detail)
    when 'Infernal fire' then ally_damage(seat,field(1-seat).map { |a| [a,1] })
    when 'Healing Stream Totem' then field(seat).each { |c| heal(c,1) }
    when 'Spirit Healer' then revive_wounded(@active)
    when 'Last Stand' then last_stand_upkeep(seat,detail)
    when 'Illusionary Rod'
      hand = @suspended_hands.find { |h| h[:id]==detail }
      p[:hand].concat(@suspended_hands.delete(hand)[:cards]) if hand
    when 'Windseer Tarus'
      offer_payment(seat,name,1) { find(detail)[:ready]=true if find(detail) }
    when 'Green Whelp Armor'
      offer_payment(seat,name,2) do
        ally=find(detail)
        if ally && mine(1-seat)[:allies].delete(ally)
          mine(ally.fetch(:owner,1-seat))[:hand] << printed_name(ally)
        end
      end
    when 'Horns of Eranikus','Feral Rage'
      offer_payment(seat,name,1) { draw_one(seat) }
    when 'Seal of Command' then hero_damage(seat,[[find(detail),2]]) if find(detail)
    when 'Seal of the Crusader'
      ready_crusader(seat)
    when 'Seal of Wisdom' then draw_one(seat)
    when 'Seal of Light' then heal(p[:hero],2)
    when 'Windfury Weapon','Rapid Fire'
      offer_payment(seat,name,1) do
        weapon=p[:weapons].find { |w| w[:id]==detail }
        weapon[:ready]=true if weapon
        p[:hero][:ready]=true
      end
    when 'Track Humanoids'
      top=p[:deck].last
      card_decision(seat,"Track Humanoids · #{top}",['Leave on top','Put on bottom']) do |choice|
        p[:deck].unshift(p[:deck].pop) if choice=='Put on bottom'
      end if top
    when 'Rain of Fire','Curse of Agony'
      key,host,last_count,step=detail.split(':')
      source=@attachments.find { |a| a[:id]==key }
      if name=='Curse of Agony'
        amount=source ? (source[:agony]=source.fetch(:agony,0)+1) : last_count.to_i
        hero_damage(seat,[[find(host),amount]]) if find(host)
      elsif step=='end'
        hero_damage(seat,field(1-seat).map { |c| [c,1] })
      elsif source
        options=['Destroy Rain of Fire']
        options.unshift('Pay 4') if funds(seat)>=4
        card_decision(seat,name,options) do |choice|
          choice=='Pay 4' ? p[:spent]+=4 : remove_attachment(source)
        end
      end
    when 'Herod’s Shoulder'
      choices=p[:deck].uniq.select { |card| Duel::CARDS[card]['type']=='weapon' }
      card_decision(seat,'Search for a weapon',choices+['Search without finding'],optional:true) do |choice|
        if choice!='Search without finding'
          p[:deck].delete_at(p[:deck].index(choice))
          @log << "P#{seat+1} reveals #{choice}."
        end
        p[:deck].shuffle!(random:@rng)
        p[:deck] << choice unless choice=='Search without finding'
      end
    when 'Whitemane’s Chapeau'
      grave=p[:grave]
      choices=grave.select { |card| ability_card?(card) }.map { |card| grave.key(card) }
      card_decision(seat,name,choices,optional:true) { |key| p[:hand] << grave.take(key) }
    end
  end
end
