module BattleTriggers
  def battle_trigger(seat,name,detail=nil,targets:nil)
    return if targets&.empty?
    (@battle_events ||= []) << {seat:seat,name:name,detail:detail,targets:targets}
  end

  def announce_battle_triggers
    return if !@battle_events || @battle_events.empty? || @result
    return unless %i[ready draw action attack defend end].include?(@phase)
    until @battle_events.empty?
      # The active player adds simultaneous triggers before the other player.
      seat=@battle_events.any? { |e| e[:seat]==@active } ? @active : 1-@active
      events=@battle_events.select { |e| e[:seat]==seat }
      if events.size>1
        choices=events.each_with_index.to_h { |e,i| ["#{i+1}. #{e[:name]} #{Array(e[:detail]).join(" ").tr("|"," ")}".strip,e] }
        card_decision(seat,'Choose the next trigger to put on the chain',choices.keys) { |v| announce_battle_event(choices.fetch(v)) }
        return
      end
      announce_battle_event(events.first)
      return if @phase==:card_choice
    end
  end

  def announce_battle_event(event)
    @battle_events.delete_at(@battle_events.index { |e| e.equal?(event) })
    seat,name=event.values_at(:seat,:name)
    targets=event[:targets]
    if targets
      available=characters.map { |c| c[:id] } + @players.flat_map { |p| equipment(p).map { |e| e[:id] } }
      available.concat(portal_graves.map(&:first)) if ['Argent Defender','Leeza, Tomb Robber'].include?(name)
      targets=targets & available
      return if targets.empty?
      if targets.size>1
        card_decision(seat,"#{name} · Choose a target",targets) do |id|
          detail=['Vambraces of the Sadist','Blade Flurry',"Nyn'jah"].include?(name) ? [id,event[:detail]].join(':') : id
          @chain << ['battle trigger',seat,name,detail]
        end
        return
      end
    end
    detail=targets ? targets.first : event[:detail]
    detail=[detail,event[:detail]].join(':') if ['Vambraces of the Sadist','Blade Flurry',"Nyn'jah"].include?(name)
    @chain << ['battle trigger',seat,name,detail]
  end

  def destroy_ally(ally)
    seat=@players.index { |p| p[:allies].include?(ally) }
    return unless seat
    return if ally[:indestructible]==@turn || portal_immortal?(seat,ally)
    p=mine(seat)
    if Duel::CARDS[printed_name(ally)]['traits'].to_s.include?('Night Elf')
      p[:allies].count { |a| a[:name]=='High Priestess Tyrande Whisperwind' }.times { battle_trigger(seat,'make wisp') }
    end
    if Duel::CARDS.dig(printed_name(ally),'totem')
      p[:allies].count { |a| a[:name]=="Rek'gar" }.times { battle_trigger(seat,"Rek'gar",targets:outland_targets("Rek'gar",seat)) }
    end
    dramla=p[:allies].any? { |a| a[:name]=='Dramla Lifebender' } && ally.fetch(:owner,seat)==seat
    p[:allies].delete(ally)
    Array(ally[:shadowburn]).each { |i,t| battle_trigger(i,'shadowburn resource') if t==@turn }
    
    grave=mine(ally.fetch(:owner,seat))[:grave]
    (dramla ? grave.exiled : grave) << printed_name(ally) unless Duel::CARDS[printed_name(ally)]['token']
    unless Duel::CARDS[printed_name(ally)]['token']
      mine(1-seat).fetch(:recombobulation,0).times { battle_trigger(1-seat,'Operation Recombobulation') }
    end
    @players.each_with_index do |pl,owner|
      pl[:armor].count { |e| e[:name]=='Vambraces of the Sadist' }.times { battle_trigger(owner,'Vambraces of the Sadist',Duel::CARDS[printed_name(ally)]['cost'],targets:[p[:hero][:id]]) }
    end
    if !dramla && !Duel::CARDS[printed_name(ally)]['token']
      owner=ally.fetch(:owner,seat)
      key=grave.key(grave.last)
      battle_trigger(owner,'Cul Rendhoof',key) if ally[:cul_turn]==@turn
      battle_trigger(owner,"Gor'gar",key) if ally[:name]=="Gor'gar" && !ally[:ankh_used]
      portal_attachments(seat,'Corpse Run').each { battle_trigger(seat,'Corpse Run',[owner,key]) } if seat==@active
    end
    if !dramla && !Duel::CARDS[printed_name(ally)]['token']
      owner=ally.fetch(:owner,seat)
      key=grave.key(grave.last)
      battle_trigger(owner,'Cul Rendhoof',key) if ally[:cul_turn]==@turn
      battle_trigger(owner,"Gor'gar",key) if ally[:name]=="Gor'gar" && !ally[:ankh_used]
      portal_attachments(seat,'Corpse Run').each { battle_trigger(seat,'Corpse Run',[owner,key]) } if seat==@active
    end
    case ally[:name]
    when 'Erytheis' then battle_trigger(seat,ally[:name],targets:outland_targets(ally[:name],seat))
    when 'Masten Everspirit' then battle_trigger(seat,ally[:name],grave.key(grave.last)) unless dramla
    when 'Boneshanks' then battle_trigger(seat,ally[:name],targets:@players.flat_map { |pl| pl[:allies].map { |a| a[:id] } })
    when 'Arnold Flem' then battle_trigger(seat,ally[:name])
    when 'Vexra Darkfall' then battle_trigger(seat,ally[:name],targets:@players.map { |pl| pl[:hero][:id] })
    end
    @attachments.each do |a|
      if a[:name]=='Circle of Life'
        battle_trigger(a[:owner],a[:name],[seat,printed_name(ally)].join('|'))
      elsif a[:name]=='Corruption' && a[:host]==ally[:id]
        battle_trigger(a[:owner],a[:name],seat)
      end
    end
    Array(ally[:shadow_bolts]).count(@turn).times { battle_trigger(seat,'Shadow Bolt',seat) }
  end

  def battle_damage_triggers(target,amount,source)
    victim=@players.index { |p| p[:hero].equal?(target) || p[:allies].include?(target) }
    return unless victim
    if !mine(victim)[:hero].equal?(target)
      @players.each_with_index do |p,seat|
        p[:allies].count { |a| a[:name]=='Skorn, Mistress of Shadow' }.times do
          battle_trigger(seat,'Skorn, Mistress of Shadow',[victim,amount])
        end
      end
    end
    if @combat_damage && source
      @attachments.count { |a| a[:owner]==victim && a[:name]=='Retribution Aura' }.times do
        battle_trigger(victim,'Retribution Aura',[source[:id],target.equal?(mine(victim)[:hero])])
      end
    end
  end

  def stance_damage(source,target,amount,bypass)
    return amount if @attachments.empty?
    @attachments.each do |a|
      hero=mine(a[:owner])[:hero]
      count=(source.equal?(hero) ? 1 : 0)+(target.equal?(hero) ? 1 : 0)
      case a[:name]
      when 'Berserker Stance' then amount+=count
      when 'Defensive Stance' then amount-=count unless bypass
      when 'Devotion Aura' then amount-=1 if !bypass && field(a[:owner]).include?(target)
      end
    end
    [amount,0].max
  end

  def battle_power_moves
    moves=talent_power_moves
    mine[:allies].each do |a|
      id=a[:id]
      if a[:smash_turn]==@turn && a[:ready] && can_activate_now?(a)
        @players.each { |p| p[:allies].each { |other| moves << "smash|#{id}|#{other[:id]}" } }
      end
      if a[:name]=='Landro Longshot' && a[:ready] && can_activate_now?(a) && funds(@actor)>=1
        mine[:hand].uniq.each { |name| moves << "gamble|#{id}|#{name}" }
      elsif a[:name]=='Ophelia Barrows' && funds(@actor)>=1
        @players.each_with_index do |p,i|
          p[:grave].each do |entry|
            moves << "purify grave|#{id}|#{i}:#{p[:grave].key(entry)}" if Duel::CARDS[entry]['type']=='ally'
          end
        end
      end
    end
    moves
  end

  def landro_flip(seat)
    if @rng.rand(2).zero?
      @log << 'Landro Longshot wins the flip.'
      2.times { draw_one(seat) }
    else
      @log << 'Landro Longshot loses the flip.'
      offer_payment(seat,'Landro Longshot · Flip again?',2) { landro_flip(seat) }
    end
  end

  def cleanse_attachments(seat,host)
    attached=@attachments.select { |a| a[:host]==host }
    card_decision(seat,'Cleanse · Choose an attachment to destroy',attached.map { |a| a[:id] },optional:true) do |id|
      remove_attachment(attached.find { |a| a[:id]==id })
      cleanse_attachments(seat,host)
    end
  end

  def resolve_battle_trigger(seat,name,detail)
    p=mine(seat)
    case name
    when 'expire attachment'
      a=@attachments.find { |e| e[:id]==detail }
      remove_attachment(a) if a
    when 'holy reflection' then hero_damage(seat,[[find(detail[0]),detail[1]]]) if find(detail[0])
    when '"He Who Has No Life"' then destroy_ally(find(detail)) if find(detail)
    when 'Barak the Shamed' then secret_number(seat,detail)
    when 'Spiritual Healing','Lord Grayson Shadowbreaker' then heal(find(detail),2) if find(detail)
    when 'Searing Totem' then ally_damage(seat,[[find(detail),1]]) if find(detail)
    when 'Windfury Totem' then offer_payment(seat,name,1) { find(detail)[:ready]=true if find(detail) }
    when 'Circle of Life'
      owner,card=detail.split('|',2)
      owner=owner.to_i
      deck=mine(owner)[:deck]
      options=['Search without finding']
      options.unshift(card) if deck.include?(card)
      card_decision(owner,name,options,optional:true) do |choice|
        if choice==card
          deck.delete_at(deck.index(card))
          resolve(['play',owner,card,nil])
          mine(owner)[:allies].last[:ready]=false
        end
        deck.shuffle!(random:@rng)
      end
    when 'Masten Everspirit'
      return unless p[:grave].any? { |e| p[:grave].key(e)==detail }
      card_decision(seat,name,['Return to hand'],optional:true) { p[:hand] << p[:grave].take(detail) }
    when 'Shadow Bolt','Corruption' then choose_discards(detail,1)
    when 'Flametongue Weapon' then hero_damage(seat,[[find(detail),1]]) if find(detail)
    when 'Chops','Crimson Felt Hat','Halberd of Smiting'
      target=find(detail) || @players.flat_map { |pl| equipment(pl) }.find { |e| e[:id]==detail }
      if target && (name!='Halberd of Smiting' || target[:damage].positive?)
        card_decision(seat,name,['Use power'],optional:true) { name=='Halberd of Smiting' ? destroy_ally(target) : target[:ready]=false }
      end
    when 'High Overlord Saurfang' then destroy_ally(find(detail)) if find(detail)
    when 'Will of Arlokk' then heal(find(detail),3) if find(detail)
    when "Jin'do's Judgement" then mine(detail)[:hero][:damage]+=1
    when "Mugger's Belt" then draw_one(seat); choose_discards(1-seat,1)
    when "Lok'delar, Stave of the Ancient Keepers"
      p[:weapons].select { |w| Duel::CARDS[w[:name]]['slot']=='Ranged' }.each { |w| w[:growth]=w.fetch(:growth,0)+1 }
    when 'Anger Management' then resource_from_deck(seat)
    when 'Vambraces of the Sadist'
      key,amount=detail.split(':')
      hero_damage(seat,[[find(key),amount.to_i]]) if find(key)
    when 'Aleyah Dawnborn' then heal(p[:hero],detail)
    when "Penelope's Rose",'Kallipssa','Master Mathias Shaw' then draw_one(seat)
    when 'Arnold Flem' then ally_damage(seat,field(1-seat).map { |c| [c,1] })
    when 'Boneshanks' then destroy_ally(find(detail)) if find(detail)
    when 'Vexra Darkfall'
      hero=find(detail)
      owner=@players.index { |pl| pl[:hero].equal?(hero) }
      ally_damage(seat,[[hero,mine(owner)[:hand].size]]) if owner
    when 'Skorn, Mistress of Shadow'
      owner,amount=detail
      ally_damage(seat,[[mine(owner)[:hero],amount]])
    when 'Retribution Aura'
      key,hero_source=detail
      damage([[find(key),1]],source_seat:seat,hero_source:hero_source) if find(key)
    when 'Crippling Poison'
      target=find(detail)
      return unless target
      owner=field(0).include?(target) ? 0 : 1
      options=['Exhaust']
      options << 'Pay 3' if funds(owner)>=3
      card_decision(owner,name,options) { |choice| choice=='Pay 3' ? mine(owner)[:spent]+=3 : target[:ready]=false }
    when 'Gartok Skullsplitter','Voss Treebender'
      target=find(detail) || @players.flat_map { |pl| pl[:armor] }.find { |a| a[:id]==detail }
      card_decision(seat,name,['Exhaust'],optional:true) { target[:ready]=false } if target
    when 'Headmaster’s Charge'
      card_decision(seat,name,field(seat).select { |c| c[:ready] }.map { |c| c[:id] },optional:true) do |key|
        find(key)[:ready]=false
        draw_one(seat)
      end
    when 'The Shatterer'
      owner=1-seat
      options=['Destroy a weapon']
      options << 'Pay 2' if funds(owner)>=2
      card_decision(owner,name,options) do |choice|
        if choice=='Pay 2'
          mine(owner)[:spent]+=2
        else
          card_decision(seat,'Choose a weapon to destroy',mine(owner)[:weapons].map { |w| w[:id] }) { |id| destroy_equipment(id) }
        end
      end
    end
  end
end
