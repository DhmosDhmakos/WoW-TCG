module PortalPowers
  def portal_target_argument(op,name,argument)
    return nil if op=='battle trigger' && ['Shadowfiend','One-Thousand-Battles','Shawn of the Dead','Tremor Totem','Ringo'].include?(name)
    return nil if op=='battle trigger' && ['Kulvo Jadefist','Tinkmaster Overspark','Izza Spindleflame'].include?(name)
    if op=='invoke'
      return nil if ['Aspect of the Monkey','Stellaris','Faesha Firestalker','Snarl Hellwind','Lifebloom'].include?(name)
      return nil if ['Draenei Survivor','High Priestess Tyrande Whisperwind','Boat to Booty Bay'].include?(name)
      return nil if ['Lightwell','Onslaught Girdle','Rest and Relaxation'].include?(name)
      return argument.split(':').last if argument && ['Gertha, The Old Crone','Ritual Sacrifice'].include?(name)
    end
    return nil if op=='battle trigger' && ['Stone Guard Rashun','Naolin Sunsurge','consume ward','Mind Vision'].include?(name)
    argument
  end

  def portal_permanent(key)
    find(key) || @attachments.find { |a| a[:id]==key } || @players.flat_map { |p| equipment(p) }.find { |e| e[:id]==key }
  end

  def portal_graves
    @players.flat_map.with_index do |p,i|
      g=p[:grave]
      g.map { |n| ["P#{i+1} #{g.key(n)}",g,n] }
    end
  end

  def portal_choices(title,seat,options,selected=[],limit:nil,&done)
    return done.call(selected) if options.empty? || selected.size==limit
    card_decision(seat,title,options+['Done']) do |pick|
      if pick=='Done'
        done.call(selected)
      else
        portal_choices(title,seat,options-[pick],selected+[pick],limit:limit,&done)
      end
    end
  end

  def portal_power_options(a,p,seat)
    ready=a[:ready]!=false
    hero=p[:hero]
    funds_left=funds(seat)
    allies=p[:allies]
    expendable=allies.reject { |c| c[:indestructible]==@turn }.map { |c| c[:id] }
    case a[:name]
    when 'Lifebloom','Moonfire' then [nil] if funds_left>=1
    when "Gone Fishin'" then [nil] if seat==@active && ready && funds_left>=2
    when 'Stellaris' then allies.select { |ally| ally[:ready] }.map { |ally| ally[:id] }
    when 'Aspect of the Monkey' then p[:hand].uniq if a[:used_turn]!=@turn
    when 'Faesha Firestalker' then resource_ids(seat)
    when 'Snarl Hellwind' then expendable-[a[:id]]
    when 'Mana Jade' then [nil] if funds_left>=2
    when 'Travel Form' then [nil] if hero[:ready]
    when 'Evocation' then [nil] if funds_left>=2
    when 'Conjured Sparkling Water'
      options=[]
      options << 'refresh' if funds_left>=4
      options.concat(%w[P1 P2]) if seat==@active && funds_left>=1
      options
    when 'Clarity of Thought' then [nil] if ready && hero[:damage]==0
    when 'Inner Focus' then [nil]
    when 'Lightwell'
      field(seat).select { |c| c[:ready] && (c==hero || can_activate_now?(c)) && !c[:printed_name] }.map { |c| c[:id] }
    when 'Mortal Delights' then [nil] if funds_left>=1
    when 'Ritual Sacrifice' then expendable.product(spell_targets({'target'=>'character'},seat)).map { |pair| pair.join(':') }
    when 'Vigilance' then [nil] if ready && seat!=@active
    when 'Heroic Presence' then [nil] if funds_left>=2
    when 'Rest and Relaxation' then allies.select { |c| c[:ready] }.map { |c| c[:id] }.combination(2).map { |pair| pair.join(':') } if ready && funds_left>=1
    when '"Chipper" Ironbane'
      spell_targets({'target'=>'ability or equipment'},seat).select { |id| Duel::CARDS[portal_permanent(id)[:name]]['cost']<=funds_left } if expendable.include?(a[:id])
    when 'Gertha, The Old Crone'
      expendable.product(spell_targets({'target'=>'ally'},seat)).map { |pair| pair.join(':') } if ready && can_activate_now?(a) && funds_left>=1
    when 'Lynda Steele' then spell_targets({'target'=>'ally'},seat) if funds_left>=1
    when 'Dark Cleric Ismantal' then spell_targets({'target'=>'character'},seat) if seat==@active && funds_left>=4
    when 'Field Repair Bot 74A' then [nil] if hero[:ready] && funds_left>=1
    when 'Onslaught Girdle' then p[:armor].select { |c| c[:ready] }.map { |c| c[:id] }
    when 'Staff of Dominance' then spell_targets({'target'=>'ally'},seat).select { |id| Duel::CARDS[printed_name(find(id))]['cost']<=funds_left } if ready && seat==@active
    end
  end

  def additional_power_moves
    p=mine
    sources=p[:allies]+equipment(p)+@attachments.select { |a| a[:owner]==@actor }
    super + sources.flat_map do |a|
      Array(portal_power_options(a,p,@actor)).map { |id| ['invoke',a[:id],id].compact.join('|') }
    end
  end

  def pay_additional_power(key,choice)
    a=portal_permanent(key)
    name=a[:name]
    first,second=choice.to_s.split(':')
    cost=case name
         when 'Lifebloom'
           choice=a[:host]
           remove_attachment(a)
           1
         when 'Moonfire' then 1
         when "Gone Fishin'" then a[:ready]=false; 2
         when 'Aspect of the Monkey'
           mine[:grave] << remove_from_hand(choice)
           a[:used_turn]=@turn
           0
         when 'Stellaris' then find(choice)[:ready]=false; 0
         when 'Faesha Firestalker' then destroy_resource(choice); 0
         when 'Snarl Hellwind' then destroy_ally(find(choice)); 0
         when 'Mana Jade' then remove_attachment(a); 2
         when 'Travel Form','Field Repair Bot 74A'
           mine[:hero][:ready]=false
           name=='Travel Form' ? 0 : 1
         when 'Evocation','Heroic Presence' then 2
         when 'Clarity of Thought','Vigilance' then a[:ready]=false; 0
         when 'Inner Focus' then remove_attachment(a); 0
         when 'Mortal Delights' then mine[:hero][:damage]+=3; 1
         when 'Lightwell' then find(first)[:ready]=false; 0
         when 'Ritual Sacrifice','Gertha, The Old Crone'
           a[:ready]=false if name.start_with?('Gertha')
           sacrifice_ally(@actor,find(first))
           choice=second
           name=='Ritual Sacrifice' ? 0 : 1
         when 'Rest and Relaxation'
           [a,find(first),find(second)].each { |c| c[:ready]=false }; 1
         when 'Conjured Sparkling Water'
           remove_attachment(a) if choice=='refresh'
           choice=='refresh' ? 4 : 1
         when '"Chipper" Ironbane','Staff of Dominance'
           target=portal_permanent(first)
           amount=Duel::CARDS[target[:printed_name] || target[:name]]['cost']
           name=='Staff of Dominance' ? destroy_equipment(key) : sacrifice_ally(@actor,a)
           amount
         when 'Onslaught Girdle' then portal_exhaust_armor(@actor,portal_permanent(first)); 0
         when 'Lynda Steele' then 1
         when 'Dark Cleric Ismantal' then 4
         else return super
         end
    mine[:spent]+=cost
    ["#{name}~#{key}",choice]
  end

  def resolve_additional_power(seat,origin,choice)
    name,key=origin.split('~')
    p=mine(seat)
    case name
    when 'Moonfire' then return_ability_to_hand(key) if portal_permanent(key)
    when 'Lifebloom' then heal(find(choice),4) if find(choice)
    when "Gone Fishin'"
      3.times { draw_one(seat) unless @result }
      p[:skip_turns]=p.fetch(:skip_turns,0)+1
    when 'Aspect of the Monkey' then p[:monkey_uses]=p.fetch(:monkey_uses,0)+1
    when 'Stellaris'
      weapon=portal_permanent(key)
      weapon[:stellaris_discount]=weapon.fetch(:stellaris_discount,0)+1 if weapon
    when 'Faesha Firestalker' then grant_turn_keywords(find(key),['Long-Range']) if find(key)
    when 'Snarl Hellwind'
      if (ally=find(key))
        ally[:atk]+=1
        ally[:turn_bonus]=ally.fetch(:turn_bonus,0)+1
      end
    when 'Mana Jade' then 3.times { draw_one(seat) unless @result }
    when 'Travel Form' then p[:quest_reduction]=p.fetch(:quest_reduction,0)+1
    when 'Evocation','Clarity of Thought','Mortal Delights','Rest and Relaxation' then draw_one(seat)
    when 'Inner Focus' then p[:inner_focus]=p.fetch(:inner_focus,0)+1
    when 'Vigilance' then p[:hero][:ready]=true
    when 'Conjured Sparkling Water'
      if choice=='refresh'
        p[:spent]=0
      elsif (a=portal_permanent(key))
        a[:original_owner] ||= a[:owner]
        a[:owner]=choice=='P1' ? 0 : 1
      end
    when 'Lightwell' then heal(find(choice),2) if find(choice)
    when 'Heroic Presence'
      p[:allies].each { |c| c[:atk]+=1; c[:turn_bonus]=c.fetch(:turn_bonus,0)+1 }
    when 'Ritual Sacrifice' then hero_damage(seat,[[find(choice),1]]) if find(choice)
    when 'Gertha, The Old Crone' then destroy_ally(find(choice)) if find(choice)
    when '"Chipper" Ironbane' then equipment_id?(choice) ? destroy_equipment(choice) : destroy_ability(choice)
    when 'Lynda Steele' then find(choice)[:must_attack]=@turn if find(choice)
    when 'Staff of Dominance' then control_ally(find(choice),seat,:permanent)
    when 'Onslaught Girdle' then p[:weapons].each { |w| w[:girdle]=w.fetch(:girdle,0)+1 }
    when 'Field Repair Bot 74A'
      cards=p[:grave].uniq.select { |n| %w[armor weapon item].include?(Duel::CARDS[n]['type']) }
      card_decision(seat,name,cards) { |n| p[:hand]<<p[:grave].delete_at(p[:grave].index(n)) }
    when 'Dark Cleric Ismantal'
      target=find(choice)
      if target
        owner=field(seat).include?(target) ? seat : 1-seat
        damage([[target,1]],source_seat:seat) { |packets| choose_discards(owner,packets.sum(&:last)) }
      end
    else super
    end
  end

  def portal_exhaust_armor(seat,armor)
    armor[:ready]=false
    portal_grave_trigger(seat,armor[:name]) if armor[:name]=='Argent Defender'
  end

  def portal_grave_trigger(seat,name)
    ids=portal_graves.map(&:first)
    battle_trigger(seat,name,targets:ids) unless ids.empty?
  end

  def portal_modal_reward(seat,name,selection)
    mode,id=selection.split('~')
    return draw_one(seat) if mode=='draw'
    p=mine(seat)
    finish=-> { draw_one(seat) if mode=='both' }
    owner=id=='P1' ? 0 : 1
    case name
    when 'Thwarting Kolkar Aggression'
      quests=mine(owner)[:quests]
      return finish.call if quests.empty?
      card_decision(owner,name,quests.uniq) { |n| quests.delete_at(quests.index(n)); finish.call }
    when 'Manhunt'
      hand=mine(owner)[:hand]
      card_decision(seat,'Name an ally',Duel::CARDS.keys.select { |n| Duel::CARDS[n]['type']=='ally' && !Duel::CARDS[n]['token'] }) do |n|
        @log << "#{name} reveals #{hand.join(', ')}."
        mine(owner)[:grave]<<hand.delete_at(hand.index(n)) if hand.include?(n)
        finish.call
      end
    when 'A New Plague'
      return finish.call if p[:allies].empty?
      portal_destroy_choices([@active,1-@active],[],&finish)
    when 'Poison Water'
      g=p[:grave]
      portal_choices(name,seat,g.map { |c| g.key(c) }) do |keys|
        keys.each { |k| p[:deck]<<g.take(k) }
        p[:deck].shuffle!(random:@rng)
        finish.call
      end
    end
  end

  def portal_destroy_choices(seats,chosen,&finish)
    if seats.empty?
      chosen.each { |c| destroy_ally(c) }
      return finish.call
    end
    seat,*rest=seats
    options=mine(seat)[:allies].map { |a| a[:id] }
    return portal_destroy_choices(rest,chosen,&finish) if options.empty?
    card_decision(seat,'Choose an ally to destroy',options) { |key| portal_destroy_choices(rest,chosen+[find(key)],&finish) }
  end

  def resolve_battle_trigger(seat,name,detail)
    p=mine(seat)
    case name
    when 'consume ward'
      a=portal_permanent(detail)
      if a
        a[:counters]-=1 if a[:counters]
        remove_attachment(a) unless a[:counters].to_i>0
      end
    when 'Thorns','Lightning Shield'
      key,target_id=detail
      source=portal_permanent(key)
      target=find(target_id)
      if name=='Lightning Shield'
        return unless source && source[:counters].positive?
        source[:counters]-=1
        remove_attachment(source) if source[:counters].zero?
        hero_damage(seat,[[target,2]]) if target
      elsif target
        if key==p[:hero][:id]
          hero_damage(seat,[[target,1]])
        else
          damage([[target,1]],source_seat:seat)
        end
      end
    when 'Naolin draw' then draw_one(seat)
    when 'Naolin Sunsurge' then destroy_ally(find(detail)) if find(detail) && p[:ability_turn]!=@turn
    when 'Inner Focus'
      max=[detail,p[:spent]].min
      card_decision(seat,'How many resources to ready?',(0..max).map(&:to_s)) { |n| p[:spent]-=n.to_i }
    when 'Mind Vision'
      if (a=portal_permanent(detail))
        remove_attachment(a)
        draw_one(seat)
      end
    when 'Wisp'
      offer_payment(seat,name,1) { n=p[:grave].take(detail); p[:hand]<<n if n } if p[:grave].any? { |n| p[:grave].key(n)==detail }
    when 'Stone Guard Rashun' then find(detail)[:ready]=false if find(detail)
    when 'Argent Defender','Leeza, Tomb Robber'
      row=portal_graves.find { |r| r.first==detail }
      card_decision(seat,name,['Remove card'],optional:true) { row[1].exile(row[1].key(row[2])) } if row
    when 'Operation Recombobulation'
      g=p[:grave]
      options=g.select { |n| Duel::CARDS[n]['type']=='ally' }.uniq
      card_decision(seat,name,options,optional:true) { |n| p[:hand]<<g.delete_at(g.index(n)) }
    when 'The Lobotomizer' then portal_destroy_resources([@active,1-@active],[])
    when 'Vestia Abiectus'
      choices=spell_targets({'target'=>'ability permanent'},seat).select { |key| (c=portal_permanent(key)) && (c[:owner]==seat || p[:allies].include?(c)) }
      card_decision(seat,name,choices,optional:true) do |key|
        a=portal_permanent(key)
        if @attachments.delete(a)
          mine(a.fetch(:original_owner,a[:owner]))[:hand]<<a[:name]
        elsif p[:allies].delete(a)
          mine(a[:owner])[:hand]<<printed_name(a)
        end
      end
    else super
    end
  end

  def portal_destroy_resources(seats,chosen)
    return chosen.each { |id| destroy_resource(id) } if seats.empty?
    seat,*rest=seats
    ids=resource_ids(seat)
    return portal_destroy_resources(rest,chosen) if ids.empty?
    card_decision(seat,'Choose a resource to destroy',ids) { |id| portal_destroy_resources(rest,chosen+[id]) }
  end
end
