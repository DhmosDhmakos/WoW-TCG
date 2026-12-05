module OutlandPowers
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
