module SetPowers
  HERO_COST = {
    "Deacon Markus Hallow" => 6,
    "Fillet, Kneecapper Extraordinaire" => 3,
    "Kana Nassis" => 2,
    "Ozzati" => 4,
    "Yanna Dai'shalan" => 3,
    "Harrigan Soulsunder" => 2,
    "Indalamar" => 3,
    "Mojo Shaper Ojo'mon" => 4,
    "Nathadan" => 3,
    "Moala Stonebinder" => 2,
    "Rotun Daggerhand" => 3,
    "Thatia Truthbringer" => 4,
    "Raesa Morningstar" => 2,
    "Ona Skyshot" => 2,
    "Anchorite Kalinna"=>0,
    "Grumpherys"=>3,
    "Nathressa Darkstrider"=>1,
    "Phadalus the Enlightened"=>3,
    "Ruby Gemsparkle"=>5,
    "Savin Lightguard"=>6,
    "Telrander"=>3,
    "Victoria Jaton"=>2,
    "Zenith Shadowforce"=>2,
    "Aleyah Dawnborn"=>4,
    "Azarak Wolfsblood"=>0,
    "Bulkas Wildhorn"=>3,
    "Daspien Bladedancer"=>5,
    "Haruka Skycaller"=>2,
    "Mojo Mender Ja'nah"=>2,
    "Morganis Blackvein"=>4,
    "Morova of the Sands"=>10,
    "Pagatha Soulbinder"=>5,
    "Mazar"=>3,"Cul Rendhoof"=>3,"Exaura the Cryptkeeper"=>2,"Zomm Hopeslayer"=>0,
'Thangal'=>3,'Elendril'=>1,'Kayleitha'=>2,'Sen’zir Beastwalker'=>3,'Radak Doombringer'=>0,'Graccus'=>3,'Dizdemona'=>3,'Grennan Stormspeaker'=>5,'Gorebelly'=>1,'Litori Frostburn'=>2,'Moonshadow'=>3,'Timmo Shadestep'=>5,'Omedus the Punisher'=>3,'Boris Brightbeard'=>0}.freeze

  def hero_moves
    name = mine[:hero][:name]
    return [] unless mine[:power].zero? && funds(@actor) >= HERO_COST.fetch(name)
    targets = case name
              when 'Mazar'
                @actor==@active ? spell_targets({'target'=>'buried pet'},@actor).product(spell_targets({'target'=>'ally'},@actor)).map { |pair| pair.join('~') } : []
              when 'Cul Rendhoof' then spell_targets({'target'=>'friendly ally'},@actor)
              when 'Exaura the Cryptkeeper'
                @actor==@active ? portal_graves.select { |_,_,n| Duel::CARDS[n]['type']=='ally' }.group_by { |key,_,_| key[0,2] }.values.flat_map { |entries| entries.map(&:first).combination(2).map { |pair| pair.join('~') } } : []
              when 'Zomm Hopeslayer' then (0..mine(@actor)[:grave].exiled.count { |card| Duel::CARDS.dig(card,'combo') }).map(&:to_s)
              when 'Moala Stonebinder' then [nil]
              when 'Rotun Daggerhand' then spell_targets({'target'=>'character'},@actor)
              when 'Thatia Truthbringer' then spell_targets({'target'=>'modal character'},@actor).map { |v| v.sub('damage:','prevent:') }
              when 'Raesa Morningstar' then @actor==@active ? spell_targets({'target'=>'ability permanent'},@actor) : []
              when 'Deacon Markus Hallow' then @actor == @active ? spell_targets({'target'=>'opposing ally'}, @actor) : []
              when "Yanna Dai'shalan" then @actor == @active ? spell_targets({'target'=>'ally'}, @actor) : []
              when 'Ozzati', "Mojo Shaper Ojo'mon" then @actor == @active ? [nil] : []
              when 'Nathadan' then spell_targets({'target'=>'friendly ally'}, @actor)
              when 'Ona Skyshot'
                @players.flat_map { |pl| pl[:weapons] }.select { |w| Duel::CARDS[w[:name]]['slot']=='Ranged' && equipment_targetable?(w,@actor) }.map { |w| w[:id] }
              when 'Fillet, Kneecapper Extraordinaire', 'Kana Nassis', 'Harrigan Soulsunder', 'Indalamar' then [nil]
              when 'Anchorite Kalinna'
                spell_targets({'target'=>'ability permanent'},@actor).select { |id| ability_cost_by_id(id)<=funds(@actor) }
              when 'Grumpherys','Nathressa Darkstrider','Ruby Gemsparkle','Savin Lightguard','Victoria Jaton','Aleyah Dawnborn','Morganis Blackvein' then [nil]
              when 'Phadalus the Enlightened' then @active==@actor ? [nil] : []
              when 'Telrander' then forms(@actor).any? { |a| Duel::CARDS[a[:name]]['form']=='Cat' } ? [nil] : []
              when 'Zenith Shadowforce' then [mine(1-@actor)[:hero][:id]]
              when 'Azarak Wolfsblood' then characters.flat_map { |c| (0..funds(@actor)).map { |n| "#{c[:id]}:#{n}" } }
              when 'Bulkas Wildhorn' then @active==@actor ? spell_targets({'target'=>'damaged ally'},@actor) : []
              when 'Daspien Bladedancer','Morova of the Sands' then characters.map { |c| c[:id] }
              when 'Haruka Skycaller' then @players.flat_map { |p| p[:weapons] }.reject { |w| Duel::CARDS[w[:name]]['slot']=='Ranged' }.map { |w| w[:id] }
              when "Mojo Mender Ja'nah" then spell_targets({'target'=>'ally'},@actor)
              when 'Pagatha Soulbinder' then @chain.filter_map { |op,_,n,_,id| id if op=='play' && Duel::CARDS[n]['type']=='ally' }
              when 'Thangal' then forms(@actor).empty? ? [] : [nil]
              when 'Moonshadow','Gorebelly','Elendril','Kayleitha' then [nil]
              when 'Litori Frostburn' then characters.map { |c| c[:id] }
              when 'Omedus the Punisher' then @players.map { |p| p[:hero][:id] }
              when 'Timmo Shadestep' then @actor == @active ? spell_targets({'target'=>'exhausted ally'},@actor) : []
              when 'Sen’zir Beastwalker' then [nil]
              when 'Radak Doombringer'
                return [] unless @actor==@active
                pets = mine[:allies].select { |a| Duel::CARDS[a[:name]]['pet'] && funds(@actor)>=Duel::CARDS[a[:name]]['cost'] }
                pets.map { |a| a[:id] }.product(characters.map { |c| c[:id] }).map { |pair| pair.join(':') }
              when 'Graccus' then characters.map { |c| c[:id] }
              when 'Grennan Stormspeaker'
                return [] unless @actor == @active
                characters.map { |c| c[:id] }.permutation(2).map { |pair| pair.join(':') }
              when 'Dizdemona'
                return [] unless @actor == @active
                hero = mine[:hero]
                spell_targets({'target'=>'ally'},@actor).flat_map do |id|
                  (0..(hero[:hp]-hero[:damage])).map { |n| "#{id}:#{n}" }
                end
              when 'Boris Brightbeard'
                return [] unless @actor == @active
                characters.flat_map { |c| (0..funds(@actor)).map { |x| "#{c[:id]}:#{x}" } }
              end
    targets.map { |id| ['hero power', name, id].compact.join('|') }
  end

  def return_ability_to_hand(id)
    ability = @attachments.find { |a| a[:id] == id }
    if ability
      @attachments.delete(ability)
      mine(ability.fetch(:original_owner,ability[:owner]))[:hand] << ability[:name]
    elsif (totem=find(id))
      owner=@players.find { |pl| pl[:allies].include?(totem) }
      owner[:allies].delete(totem)
      mine(totem.fetch(:owner,@players.index(owner)))[:hand] << printed_name(totem)
    end
  end

  def ability_cost_by_id(id)
    source = @attachments.find { |a| a[:id]==id } || find(id)
    Duel::CARDS.fetch(source[:name]).fetch('cost') if source
  end

  def resolve_hero(seat,name,id)
    p = mine(seat)
    target = find(id)
    case name
    when 'Mazar'
      pet,target_id=id.split('~')
      p[:grave].exile(pet)
      destroy_ally(find(target_id)) if find(target_id)
    when 'Cul Rendhoof' then target[:cul_turn]=@turn if p[:allies].include?(target)
    when 'Exaura the Cryptkeeper'
      removed=portal_graves.select { |key,_,_| id.split('~').include?(key) }
      unless removed.empty?
        removed.each { |_,grave,entry| grave.exile(grave.key(entry)) }
        draw_one(seat)
      end
    when 'Zomm Hopeslayer'
      exiled=p[:grave].exiled
      choices=exiled.each_index.select { |i| Duel::CARDS.dig(exiled[i],'combo') }.to_h { |i| ["#{exiled[i]} ##{i}",i] }
      select_exact(seat,name,choices.keys,[id.to_i,choices.size].min) do |keys|
        keys.map { |key| choices[key] }.sort.reverse_each { |index| p[:grave]<<exiled.delete_at(index) }
      end
    when 'Moala Stonebinder' then p[:protected_weapons_turn]=@turn
    when 'Rotun Daggerhand' then hero_damage(seat,[[target,1]],combat_spell:true) if target
    when 'Thatia Truthbringer'
      mode,key=id.split(':')
      unit=find(key)
      if unit
        mode=='heal' ? heal(unit,4) : unit[:shield]=unit.fetch(:shield,0)+4
      end
    when 'Raesa Morningstar' then return_ability_to_hand(id)
    when 'Deacon Markus Hallow'
      control_ally(target,seat,:permanent) if mine(1-seat)[:allies].include?(target) && mine(1-seat)[:hand].empty?
    when 'Fillet, Kneecapper Extraordinaire'
      p[:allies].each { |ally| ally[:atk] += 1; ally[:turn_bonus] = ally.fetch(:turn_bonus,0) + 1 }
    when 'Kana Nassis' then end_combat if @combat&.last == p[:hero][:id]
    when 'Nathadan' then end_combat if p[:allies].include?(target) && @combat&.last == id
    when 'Ozzati' then hero_damage(seat,field(1-seat).map { |c| [c,1] })
    when "Yanna Dai'shalan" then hero_damage(seat,[[target,p[:allies].size]]) if target
    when 'Harrigan Soulsunder'
      hero_damage(seat,field(1-seat).map { |c| [c,@attachments.count { |a| a[:host]==c[:id] }] })
    when 'Indalamar' then field(seat).each { |c| grant_turn_keywords(c,['Protector']) }
    when "Mojo Shaper Ojo'mon"
      options = p[:grave].uniq.select { |n| Duel::CARDS[n]['type']=='ally' && Duel::CARDS[n]['cost']<=2 }
      card_decision(seat,name,options) { |n| resolve(['play',seat,p[:grave].delete_at(p[:grave].index(n)),nil]) }
    when 'Ona Skyshot'
      weapon = @players.flat_map { |pl| pl[:weapons] }.find { |w| w[:id]==id }
      weapon[:ready] = true if weapon && equipment_targetable?(weapon,seat)
    when 'Anchorite Kalinna' then destroy_ability(id) if ability_cost_by_id(id)
    when 'Grumpherys'
      p[:allies].select { |a| Duel::CARDS.dig(a[:name],'pet') }.each do |a|
        a[:temporary_keys] = Array(a[:temporary_keys]) | %w[Elusive Untargetable]
      end
    when 'Nathressa Darkstrider' then p[:hero][:temporary_keys] = Array(p[:hero][:temporary_keys]) | ['Stealth']
    when 'Phadalus the Enlightened'
      options = p[:grave].select { |n| Duel::CARDS[n]['totem'] }
      card_decision(seat,name,options.uniq) { |choice| p[:hand] << p[:grave].delete_at(p[:grave].index(choice)) }
    when 'Ruby Gemsparkle' then 2.times { draw_one(seat) }
    when 'Savin Lightguard'
      @players.flat_map { |pl| pl[:allies] }.select { |a| a.dig(:hit_hero,p[:hero][:id])==@turn }.each { |a| destroy_ally(a) }
    when 'Telrander' then p[:hero][:ready]=true
    when 'Victoria Jaton' then p[:instant_weapons_turn]=@turn
    when 'Zenith Shadowforce' then mine(1-seat)[:power]=1
    when 'Aleyah Dawnborn' then p[:aleyah_turn]=@turn
    when 'Azarak Wolfsblood'
      key,amount=id.split(':')
      ally=find(key)
      (ally[:azarak] ||= {})[p[:hero][:id]]=[@turn,amount.to_i] if ally
    when 'Bulkas Wildhorn' then destroy_ally(target) if target && target[:damage].positive? && @players.any? { |pl| pl[:allies].include?(target) }
    when 'Daspien Bladedancer'
      amount=p[:weapons].reject { |w| Duel::CARDS[w[:name]]['slot']=='Ranged' }.sum { |w| weapon_attack(p,w) }
      hero_damage(seat,[[target,amount]]) if target
    when 'Haruka Skycaller'
      weapon=@players.flat_map { |pl| pl[:weapons] }.find { |w| w[:id]==id }
      weapon[:ready]=true if weapon
    when "Mojo Mender Ja'nah" then heal(target,target[:damage]) if target
    when 'Morganis Blackvein' then mine(1-seat)[:no_draw_turn]=@turn
    when 'Morova of the Sands' then hero_damage(seat,[[target,7]]) if target
    when 'Pagatha Soulbinder' then interrupt_link(id)
    when 'Sen’zir Beastwalker'
      unless spell_targets({'target'=>'buried pet'},seat).empty?
        @pet_resume,@phase,@actor = @phase,:recover_pet,seat
      end
    when 'Radak Doombringer'
      key,cost = id.split(':')
      hero_damage(seat,[[find(key),cost.to_i]]) if find(key)
    when 'Thangal' then p[:hero][:ready] = true
    when 'Elendril' then p[:ranged_bonus] = 3
    when 'Kayleitha' then p[:hero][:stealth_guard] = true
    when 'Graccus' then target[:shield] = target.fetch(:shield,0)+3 if target
    when 'Dizdemona'
      key,amount = id.split(':')
      hero_damage(seat,[[find(key),amount.to_i]]) if find(key)
    when 'Grennan Stormspeaker'
      first,second = id.split(':').map { |key| find(key) }
      if first
        hero_damage(seat,[[first,3]]) { heal(second,3) if second }
      elsif second
        heal(second,3)
      end
    when 'Gorebelly' then p[:strike_discount] = 3
    when 'Litori Frostburn' then target[:frozen] = true if target
    when 'Boris Brightbeard'
      key, amount = id.split(':')
      heal(find(key),amount.to_i) if find(key)
    when 'Moonshadow'
      count = p[:hand].size
      p[:deck] = (p[:deck]+p[:hand]).shuffle(random: @rng)
      p[:hand] = []
      count.times { draw_one(seat) }
    when 'Omedus the Punisher'
      owner = @players.find { |pl| pl[:hero].equal?(target) }
      hero_damage(seat,[[target,7-owner[:hand].size]]) if owner
    when 'Timmo Shadestep'
      owner = @players.find { |pl| pl[:allies].include?(target) }
      if owner && !target[:ready]
        destroy_ally(target)
      end
    end
  end

  def ally_moves
    mine[:allies].flat_map do |ally|
      power = Duel::CARDS.dig(ally[:name],'power')
      next [] unless power && funds(@actor) >= power['cost']
      next [] if ['activate sacrifice','sacrifice'].include?(power['method']) && ally[:indestructible]==@turn
      next [] if power['method']=='own turn wound' && @active!=@actor
      if ['activate','wound','activate return','activate sacrifice'].include?(power['method'])
        next [] unless ally[:ready] && ally[:can_activate]
      end
      next [] if power['method'] == 'once' && ally[:used] == @turn
      spell_targets(power,@actor).map { |id| ['use ally',ally[:id],id].compact.join('|') }
    end
  end

  def pay_ally_power(ally)
    power = Duel::CARDS.fetch(ally[:name]).fetch('power')
    mine[:spent] += power['cost']
    ally[:ready] = false if %w[activate wound].include?(power['method'])
    ally[:damage] += 1 if ['wound','own turn wound','self wound'].include?(power['method'])
    ally[:used] = @turn if power['method'] == 'once'
    if power['method']=='activate return'
      mine[:allies].delete(ally)
      mine(ally.fetch(:owner,@actor))[:hand] << printed_name(ally)
    end
    if ['activate sacrifice','sacrifice'].include?(power['method'])
      destroy_ally(ally)
    end
  end

  def order_hand_bottom(seat,cards,draw_count)
    if cards.uniq.size<=1
      mine(seat)[:deck].unshift(*cards)
      draw_count.times { draw_one(seat) }
    else
      card_decision(seat,'Choose next card for the bottom',cards.uniq) do |choice|
        mine(seat)[:deck].unshift(cards.delete_at(cards.index(choice)))
        order_hand_bottom(seat,cards,draw_count)
      end
    end
  end

  def equipment_id?(id) = @players.any? { |pl| equipment(pl).any? { |e| e[:id]==id } }

  def grant_turn_keywords(character, keywords)
    character[:temporary_keys] = Array(character[:temporary_keys]) | keywords
    character[:keys] |= keywords
  end

  def resolve_ally_power(seat,name,id)
    power = Duel::CARDS.fetch(name).fetch('power')
    if power['effect']=='damage and heal'
      first,second=id.split(':').map { |key| find(key) }
      if first
        damage([[first,power.fetch('amount',1)]],source_seat:seat) { heal(second,power.fetch('amount',1)) if second }
      elsif second
        heal(second,power.fetch('amount',1))
      end
      return
    end
    return outland_life_arc(seat,id,false) if power['effect']=='life arc'
    return unless spell_targets(power,seat).include?(id)
    target = find(id)
    case power['effect']
    when 'another round'
      @log << 'Another round?'
      target[:frozen]=true
    when 'resource trade' then portal_destroy_resources([@active,1-@active],[])
    when 'untargetable hero' then grant_turn_keywords(mine(seat)[:hero],['Untargetable'])
    when 'grant keywords' then grant_turn_keywords(target,power.fetch('keywords'))
    when 'self long-range'
      source = find(@resolving_card[:source])
      grant_turn_keywords(source,['Long-Range']) if source
    when 'control this turn' then control_ally(target,seat,:turn,@turn)
    when 'prevent damage' then target[:prevent_damage] = true
    when 'party heal two' then field(id=='P1' ? 0 : 1).each { |c| heal(c,2) }
    when 'exhaust and heal all'
      target[:ready] = false
      heal(target,target[:damage])
    when 'prevent ally combat'
      target[:no_combat_in] = target[:no_combat_out] = @turn
    when 'withdraw' then end_combat if @combat&.include?(@resolving_card[:source])
    when 'self attack'
      if (ally=find(@resolving_card[:source]))
        ally[:atk]+=1
        ally[:turn_bonus]=ally.fetch(:turn_bonus,0)+1
      end
    when 'inspect top'
      player=mine(seat)
      card=player[:deck].last
      card_decision(seat,"Top card: #{card}",['Put into graveyard'],optional:true) { player[:grave] << player[:deck].pop } if card
    when 'cycle hand'
      player=mine(seat)
      cards=player[:hand].shift(player[:hand].size)
      order_hand_bottom(seat,cards,cards.size)
    when 'deploy ally'
      player=mine(seat)
      options=player[:hand].uniq.select { |n| Duel::CARDS[n]['type']=='ally' && Duel::CARDS[n]['cost']<=player[:resources].size }
      card_decision(seat,name,options,optional:true) { |choice| resolve(['play',seat,player[:hand].delete_at(player[:hand].index(choice)),nil]) }
    when 'destroy permanent' then equipment_id?(id) ? destroy_equipment(id) : destroy_ability(id)
    when 'destroy abilities' then (@attachments.map { |a| a[:id] } + @players.flat_map { |pl| pl[:allies].select { |a| Duel::CARDS.dig(a[:name],'totem') }.map { |a| a[:id] } }).each { |key| destroy_ability(key) }
    when 'double marked damage'
      @players.each { |player| player[:allies].each { |ally| ally[:damage] *= 2 } }
    when 'interrupt' then interrupt_link(id)
    when 'grant stealth'
      target[:temporary_keys] = Array(target[:temporary_keys]) | ['Stealth']
      target[:keys] |= ['Stealth']
    when 'shield one' then target[:shield] = target.fetch(:shield,0) + 1
    when 'mill two'
      player = mine(seat)
      player[:deck].pop(2).reverse_each { |card| player[:grave] << card }
    when 'make spider' then resolve(['play',seat,'Charlotte',nil])
    when 'pack' then mine(seat)[:pack_attack] = mine(seat).fetch(:pack_attack,0)+2
    when 'frost ping' then damage([[target,1]],source_seat:seat,freeze_targets:true)
    when 'ping','ping hero' then ally_damage(seat,[[target,1]])
    when 'ready arms'
      mine(seat)[:hero][:ready] = true
      mine(seat)[:weapons].each { |weapon| weapon[:ready] = true }
    when 'attack buff' then target[:attacking_bonus] = target.fetch(:attacking_bonus,0)+2
    when 'bounce'
      owner = @players.find { |player| player[:allies].include?(target) }
      owner[:allies].delete(target)
      mine(target.fetch(:owner,@players.index(owner)))[:hand] << printed_name(target)
    when 'area 1' then ally_damage(seat,field(1-seat).map { |c| [c,1] })
    when 'party heal 1' then field(seat).each { |c| heal(c,1) }
    when 'recover' then mine(seat)[:hand] << mine(seat)[:grave].take(id)
    when 'destroy ability' then destroy_ability(id)
    when 'destroy equipment' then destroy_equipment(id)
    when 'bounce ability' then return_ability_to_hand(id)
    when 'heal all' then heal(target,target[:damage])
    when 'heal 1', 'heal 2', 'heal 3' then heal(target,power['effect'].split.last.to_i)
    when 'exhaust' then target[:ready] = false
    when 'damage 2', 'damage 3', 'damage 5' then ally_damage(seat,[[target,power['effect'].split.last.to_i]])
    when 'no protection' then target[:no_protection] = true
    when 'buff 2'
      target[:atk] += 2
      target[:turn_bonus] = target.fetch(:turn_bonus,0) + 2
    when 'destroy'
      owner = @players.find { |p| p[:allies].include?(target) }
      destroy_ally(target)
    when 'exhaust armor'
      @players.flat_map { |p| p[:armor] }.find { |e| e[:id] == id }[:ready] = false
    when 'draw' then resolve(['draw trigger',seat,name,nil])
    end
  end

  def heal(c,amount)
    c[:damage] = [0,c[:damage]-amount].max unless c[:unhealable_turn]==@turn
  end

  def refresh_army(p)
    army = p[:allies]
    seat = @players.index(p)
    if @combat && @strike_bonus.key?(seat) && (weapon=@striking[seat])
      atk = (@strike_weapons&.dig(seat) || [weapon]).select { |w| p[:weapons].include?(w) }.sum { |w| weapon_attack(p,w) }
      p[:hero][:atk] += atk-@strike_bonus[seat]
      @strike_bonus[seat] = atk
    end
    ([p[:hero]] + army).each do |c|
      attached = @attachments.select { |a| a[:host] == c[:id] }
      {atk: 'attack_bonus', hp: 'health_bonus'}.each do |stat,key|
        value = attached.sum { |a| Duel::CARDS[a[:name]].fetch(key,0) }
        value+=p[:grave].count { |n| Duel::CARDS[n]['type']=='ally' } if c[:name]=='Stitches'
        if c.equal?(p[:hero])
          if stat==:atk
            value-=portal_attachments(seat,'Seal of the Crusader').size
            value+=portal_attachments(seat,'Blood Fury').sum { |a| a[:counters].to_i } if @combat && @combat.first==c[:id]
          end
          value += 20*@attachments.count { |a| a[:owner]==seat && a[:name]=='Last Stand' } if stat==:hp
          value += 5*p[:items].count { |item| item[:name]=='Myrmidon’s Signet' } if stat==:hp
          cats=forms(seat).count { |a| Duel::CARDS[a[:name]]['form']=='Cat' }
          bear=forms(seat).any? { |a| Duel::CARDS[a[:name]]['form']=='Bear' }
          hearts=@attachments.count { |a| a[:owner]==seat && a[:name]=='Heart of the Wild' }
          value+=10*hearts if stat==:hp && bear
          value+=@attachments.count { |a| a[:owner]==seat && a[:name]=='Cruelty' } if stat==:atk && p[:weapons].any?
          if stat==:atk && @combat && @combat.first==c[:id]
            value+=1+2*hearts if cats.positive?
            value += p[:items].count { |item| item[:name]=='Masons Fraternity Ring' }
          end
        end
        value += army.count { |a| a[:name]=="Kal'ai the Uplifting" && !a.equal?(c) } if army.include?(c)
        if stat==:atk && @combat&.include?(c[:id]) && @combat.include?(mine(1-seat)[:hero][:id])
          value-=2*mine(1-seat).fetch(:monkey_uses,0) if army.include?(c)
          value-=@attachments.count { |a| a[:owner]!=seat && a[:name]=='Lightning Reflexes' }
        end
        value -= mine(1-seat)[:allies].count { |a| a[:name]=='Hootie' } if stat==:atk
        if stat==:hp && army.include?(c)
          value += army.count { |a| a[:name]=='Piztog' && !a.equal?(c) }
          value += @attachments.count { |a| a[:name]=='Commanding Shout' && a[:owner]==seat }
        end
        if army.include?(c) && Duel::CARDS.dig(c[:name],'faction')=='Horde'
          value += 3*army.count { |a| !a.equal?(c) && a[:name]=='Warchief Thrall' }
        end
        if Duel::CARDS.dig(c[:name],'pet')
          value += 2*army.count { |a| a[:name]==(stat==:atk ? 'Malistra the Demonmistress' : 'Shadowmistress Jezebel Hawke') }
          value += 2*@attachments.count { |a| a[:owner]==seat && a[:name]=='Master of the Hunt' }
        end
        if stat == :hp && army.include?(c)
          value += army.count { |a| !a.equal?(c) && a[:name]=='Nerra Lifeboon' }
          value -= army.count { |a| !a.equal?(c) && a[:name]=='Pugg' }
        end
        if stat==:atk && @combat && @combat.include?(c[:id])
          turn,penalty=c.fetch(:azarak,{})[(@combat-[c[:id]]).first]
          value-=penalty if turn==@turn
        end
        if stat == :atk && @combat && @combat.first == c[:id]
          if c.equal?(p[:hero]) && !forms(seat).empty?
            value += @attachments.count { |a| a[:owner]==seat && a[:name]=='Nature of the Beast' } if forms(seat).any? { |a| %w[Bear Cat].include?(Duel::CARDS[a[:name]]['form']) }
            value += 2*@attachments.count { |a| a[:owner]==seat && a[:name]=='Predatory Strikes' }
          end
          value += attached.count { |a| a[:name]=='Blessing of Might' }
          druid = c.equal?(p[:hero]) ? Duel::HERO_DATA[c[:name]][1]=='Druid' : Duel::CARDS.dig(c[:name],'traits').to_s.split.include?('Druid')
          value += army.count { |a| a[:name]=='Archdruid Hamuul Runetotem' } if druid
          value += portal_attachments(seat,'Rampage').sum { |a| a.fetch(:counters,0) } if c.equal?(p[:hero])
          value += c.fetch(@combat.last==mine(1-seat)[:hero][:id] ? :attacking_hero_bonus : :attacking_ally_bonus,0)
          value += c.fetch(:attacking_bonus,0)
          value += army.count { |a| a[:name]=='Zorm Stonefury' } if army.include?(c)
          value += p.fetch(:horde_attack,0) if army.include?(c) && Duel::CARDS.dig(c[:name],'faction')=='Horde'
          if army.include?(c)
            value += p.fetch(:pack_attack,0)
            value += @attachments.count { |a| a[:owner]==seat && a[:host]==@combat.last && a[:name]=='Marked for Death' }
          end
          defender = find(@combat.last)
          value += 3 if c[:name]=='Bala Silentblade' && defender && !defender[:ready]
        end
        value += c.fetch(:defense_attack,0) if stat == :atk && @combat && @combat.last == c[:id]
        c[stat] += value-c.fetch(key,0)
        c[key] = value
      end
    end
    %w[Elusive Protector].zip(['Sentry Gwynn','Treesong']).each do |keyword,name|
      present = keyword == 'Protector' && @attachments.any? { |a| a[:owner]==@players.index(p) && ['Undaunted Defense','Stalwart Protector','Sacred Duty','Rockbiter Weapon','Defensive Stance','Vigilance'].include?(a[:name]) }
      present ||= Array(p[:hero][:temporary_keys]).include?(keyword)
      present ||= keyword=='Protector' && Duel::HERO_DATA[p[:hero][:name]][1]=='Druid' && army.any? { |a| a[:name]=='Archdruid Hamuul Runetotem' }
      present ||= keyword=='Elusive' && p[:vanish_turn]==@turn
      present ||= keyword=='Elusive' && @attachments.any? { |a| a[:owner]==seat && a[:name]=='Shadowmeld' }
      present ||= keyword=='Protector' && forms(seat).any? { |a| Duel::CARDS[a[:name]]['form']=='Bear' }
      present ||= keyword=='Protector' && p[:armor].any? { |a| a[:name]=='Draconian Deflector' }
      present ||= keyword=='Protector' && ['Boris Brightbeard','Warrax'].include?(p[:hero][:name]) && army.any? { |a| a[:name]=='King Magni Bronzebeard' }
      present ||= army.any? { |c| c[:name] == name }
      hero = p[:hero]
      next if keyword == 'Protector' && hero[:warrax_bonus]
      present ? (hero[:keys] |= [keyword]) : hero[:keys].delete(keyword)
    end
    hero = p[:hero]
    stealth = @attachments.any? { |a| a[:owner]==seat && ['Stealth','Veil of Night','Master of Deception','Vanish'].include?(a[:name]) }
    stealth ||= portal_attachments(seat,'Prowl').any? && forms(seat).any? { |a| Duel::CARDS[a[:name]]['form']=='Cat' }
    stealth ||= Array(hero[:temporary_keys]).include?('Stealth')
    stealth ? (hero[:keys] |= ['Stealth']) : hero[:keys].delete('Stealth')
    orc = ['Gorebelly','Radak Doombringer'].include?(hero[:name])
    if orc && army.any? { |a| a[:name]=='Warlord Goretooth' }
      hero[:keys] |= ['Ferocity']
    elsif !Array(hero[:temporary_keys]).include?('Ferocity')
      hero[:keys].delete('Ferocity')
    end
    owner = @players.index(p)
    shout = @attachments.count { |a| a[:owner] == owner && a[:name] == 'Battle Shout' } -
            @attachments.count { |a| a[:owner] != owner && a[:name] == 'Demoralizing Shout' } + @rallies[owner]
    shout -= 2*portal_attachments(1-seat,'Demoralizing Roar').size
    keywords = []
    keywords << 'Elusive' if @attachments.any? { |a| a[:name] == 'From the Shadows' }
    keywords << 'Ferocity' if @attachments.any? { |a| a[:name] == 'Lust for Battle' }
    army.each do |c|
      c[:atk] += shout-c.fetch(:shout,0)
      c[:shout] = shout
      base = Duel::CARDS.dig(c[:name],'keywords') || c[:keys]
      intrinsic = c[:name] == 'Thunderhead Hippogryph' ? [Duel::HERO_DATA[p[:hero][:name]].first == 'Alliance' ? 'Elusive' : 'Ferocity'] : []
      intrinsic << 'Protector' if Duel::CARDS.dig(c[:name],'traits').to_s.split.include?('Dwarf') && army.any? { |a| a[:name]=='King Magni Bronzebeard' }
      intrinsic << 'Ferocity' if Duel::CARDS.dig(c[:name],'traits').to_s.split.include?('Orc') && army.any? { |a| a[:name]=='Warlord Goretooth' }
      intrinsic << 'Protector' if Duel::CARDS.dig(c[:name],'pet') && @attachments.any? { |a| a[:owner]==seat && a[:name]=='Protect the Master' }
      intrinsic << 'Protector' if Duel::CARDS.dig(c[:name],'traits').to_s.split.include?('Druid') && army.any? { |a| a[:name]=='Archdruid Hamuul Runetotem' }
      intrinsic << 'Protector' if portal_attachments(seat,'Rallying Shout').any?
      intrinsic << 'Untargetable' if Duel::CARDS.dig(c[:name],'totem') && army.any? { |a| a[:name]=='Porto' }
      intrinsic << 'Ferocity' if c[:name]=='Snig Feralsnout' && forms(seat).any?
      intrinsic.concat(%w[Ferocity Long-Range]) if c[:name]=="Sus'vayin" && mine(1-seat)[:allies].size > army.size
      intrinsic.concat(@attachments.filter_map { |a| Duel::CARDS.dig(a[:name],'grants_keyword') if a[:host]==c[:id] })
      intrinsic << 'Protector' if army.any? { |a| a[:name]=='Field Commander Olinnae' && !a.equal?(c) }
      # Preserve fixture-specific powers on cards whose identity was supplied by a caller.
      if c[:printed_name]
        c[:keys]=[]
      elsif c.key?(:owner) || c.key?(:turn_bonus)
        c[:keys] = (base + keywords + intrinsic + Array(c[:temporary_keys])).uniq
      end
      tigers = army.count { |a| a[:name]=='Spectral Tiger' }
      alliance = Duel::HERO_DATA.fetch(hero[:name]).first == 'Alliance'
      tiger_atk = !alliance && c[:keys].include?('Ferocity') ? tigers : 0
      tiger_hp = alliance && c[:keys].include?('Elusive') ? tigers : 0
      c[:atk] += tiger_atk-c.fetch(:tiger_atk,0)
      c[:hp] += tiger_hp-c.fetch(:tiger_hp,0)
      c[:tiger_atk], c[:tiger_hp] = tiger_atk, tiger_hp
      atk, health = case c[:name]
                    when 'Savina Greysky' then [forms(seat).empty? ? 0 : 2,0]
                    when "Ash'ergi" then [c[:damage],0]
                    when 'Kagella Shadowmark' then [army.count { |a| !a[:ready] },0]
                    when 'Mordotz'
                      hosts = field(1-seat).map { |unit| unit[:id] }
                      [@attachments.count { |a| a[:owner]==seat && hosts.include?(a[:host]) }]*2
                    when 'Dayna Cousin-to-Sun' then [0,p[:resources].size]
                    when 'Debros Cousin-to-Moon' then [p[:resources].size,0]
                    when "Warcaller Zin'bawa" then [army.sum { |a| a[:damage] },0]
                    when 'Steelsmith Joseph Carroll' then [equipment(p).size]*2
                    when 'Rexxar' then [army.any? { |a| a[:summoner_id]==c[:id] } ? 3 : 0]*2
                    when 'Bluffwatchers' then [army.count { |a| a[:name]=='Bluffwatchers' }-1]*2
                    when 'Kailis Truearc' then army.size >= 4 ? [2,2] : [0,0]
                    when 'Halnar Stands-Alone' then army.size == 1 ? [3,3] : [0,0]
                    when 'Tracker Gallen' then [army.size,0]
                    when 'Blood Guard Mal’wani','Ya’mon' then [c[:damage],0]
                    when 'Tewa Wildmane' then [p[:resources].size-p[:quests].size]*2
                    else next
                    end
      c[:atk] += atk-c.fetch(:continuous_attack,0)
      c[:hp] += health-c.fetch(:continuous_health,0)
      c[:continuous_attack], c[:continuous_health] = atk, health
    end
    ['Ironforge Guards','Orgrimmar Grunts'].each do |name|
      group = army.select { |c| c[:name] == name }
      group.each do |c|
        stat = name == 'Ironforge Guards' ? :hp : :atk
        bonus = group.size - 1
        c[stat] += bonus - c.fetch(:army_bonus,0)
        c[:army_bonus] = bonus
      end
    end
  end

  def spell_targets(card, seat)
    allies = @players.flat_map { |p| p[:allies] }
    case card['target']
    when 'spell reflection'
      @chain.filter_map { |op,owner,name,target,link| link if op=='play' && owner!=seat && target==mine(seat)[:hero][:id] && ability_card?(name) }
    when 'pet and ally'
      mine(seat)[:allies].select { |a| Duel::CARDS.dig(a[:name],'pet') }.map { |a| a[:id] }.product(allies.map { |a| a[:id] }).map { |pair| pair.join(':') }
    when 'friendly defender' then mine(seat)[:allies].map { |a| a[:id] } & [@combat&.last]
    when 'victory target' then mine(seat)[:fatal_combat_turn]==@turn ? allies.map { |a| a[:id] } : []
    when 'divide fire'
      (1..characters.size).flat_map { |n| characters.map { |c| c[:id] }.combination(n).map { |group| group.join(':') } }
    when 'divide fire allies'
      (1..allies.size).flat_map { |n| allies.map { |c| c[:id] }.combination(n).map { |group| group.join(':') } }
    when 'allies set'
      (1..allies.size).flat_map { |n| allies.map { |c| c[:id] }.combination(n).map { |group| group.join(':') } }
    when 'devastate pair'
      spell_targets({'target'=>'character'},seat).product(mine(seat)[:weapons].select { |w| Duel::CARDS[w[:name]]['slot']!='Ranged' }.map { |w| w[:id] }).map { |pair| pair.join('~') }
    when 'trap attacker' then @combat && @combat.first && find(@combat.first) && @players.any? { |pl| pl[:allies].include?(find(@combat.first)) } ? ["#{@combat.first}~resources","#{@combat.first}~exhaust hero"] : []
    when 'attacker' then @combat ? [@combat.first] : []
    when 'sacrifice and ally' then mine(seat)[:allies].reject { |c| c[:indestructible]==@turn }.product(allies).map { |a,b| "#{a[:id]}:#{b[:id]}" }
    when 'pay X','finisher damage','finisher armor','totem modes','own pet','bash cost' then talent_targets(card,seat)
    when 'resource' then resource_ids(0)+resource_ids(1)
    when 'control ally' then allies.select { |a| Duel::CARDS[printed_name(a)]['cost']<=funds(seat)+mine(seat).fetch(:card_discount,0)-card['cost'] }.map { |a| a[:id] }
    when 'hero' then @players.map { |p| p[:hero][:id] }
    when 'two characters' then characters.map { |c| c[:id] }.permutation(2).map { |pair| pair.join(':') }
    when 'variable damage'
      maximum = funds(seat)+mine(seat).fetch(:card_discount,0)-card['cost']
      characters.flat_map { |c| (0..maximum).map { |n| "#{c[:id]}:#{n}" } }
    when 'modal character' then %w[damage heal].product(characters.map { |c| c[:id] }).map { |pair| pair.join(':') }
    when 'exhausted character' then characters.reject { |c| c[:ready] }.map { |c| c[:id] }
    when 'chain targets','cleave targets'
      chain = card['target'] == 'chain targets'
      ids = (chain ? characters : allies).map { |c| c[:id] }
      ['no targets'] + (1..(chain ? 3 : 2)).flat_map do |count|
        groups = ids.permutation(count)
        groups.map { |group| group.join(':') }
      end
    when 'two ally clauses'
      ids = allies.map { |c| c[:id] }
      ids.product(ids).map { |pair| pair.join(':') }
    when 'buried ally','buried equipment','buried pet'
      grave = mine(seat)[:grave]
      grave.filter_map do |entry|
        c = Duel::CARDS.fetch(entry)
        legal = case card['target']
                when 'buried ally' then c['type']=='ally'
                when 'buried pet' then c['pet']
                else %w[armor weapon item].include?(c['type'])
                end
        grave.key(entry) if legal
      end
    when 'pet' then allies.select { |a| Duel::CARDS.dig(a[:name],'pet') }.map { |a| a[:id] }
    when 'own melee' then mine(seat)[:weapons].reject { |w| Duel::CARDS[w[:name]]['slot']=='Ranged' }.map { |w| w[:id] }
    when 'poison victim' then characters.select { |c| c.dig(:hero_combat_hit,seat)==@turn }.map { |c| c[:id] }
    when 'opposing character' then field(1-seat).map { |c| c[:id] }
    when 'opposing ally' then mine(1-seat)[:allies].map { |c| c[:id] }
    when 'purgeable' then allies.select { |a| Duel::CARDS[a[:name]]['totem'] }.map { |a| a[:id] } + @attachments.reject { |a| field(seat).any? { |c| c[:id] == a[:host] } }.map { |a| a[:id] }
    when 'player' then %w[P1 P2]
    when 'undead ally' then allies.select { |a| Duel::CARDS.dig(a[:name],'traits').to_s.split.include?('Undead') }.map { |a| a[:id] }
    when 'exhausted ally' then allies.reject { |c| c[:ready] }.map { |c| c[:id] }
    when 'character' then characters.map { |c| c[:id] }
    when 'ally' then allies.map { |c| c[:id] }
    when 'ability or equipment' then spell_targets({'target'=>'ability permanent'},seat) + @players.flat_map { |pl| equipment(pl).select { |e| equipment_targetable?(e,seat) }.map { |e| e[:id] } }
    when 'expensive ally' then allies.select { |a| Duel::CARDS[printed_name(a)]['cost']>=7 }.map { |a| a[:id] }
    when 'ready ally' then allies.select { |a| a[:ready] }.map { |a| a[:id] }
    when 'small ally' then allies.select { |a| Duel::CARDS.fetch(printed_name(a)).fetch('cost') <= 4 }.map { |a| a[:id] }
    when 'opponent' then [seat.zero? ? 'P2' : 'P1']
    when 'large ally' then allies.select { |a| Duel::CARDS.fetch(printed_name(a)).fetch('cost') >= 4 }.map { |a| a[:id] }
    when 'damaged character' then characters.select { |c| c[:damage].positive? }.map { |c| c[:id] }
    when 'attacker of hero' then @combat && @combat.last==mine(seat)[:hero][:id] ? [@combat.first] : []
    when 'armor and weapon'
      pools=[:armor,:weapons].map { |zone| @players.flat_map { |p| p[zone].select { |e| equipment_targetable?(e,seat) }.map { |e| e[:id] } } }
      pools.flatten+pools[0].product(pools[1]).map { |pair| pair.join(':') }
    when 'missed attacker'
      @combat ? [] : allies.select { |a| a[:attacked_hero_turn]==@turn && a.fetch(:hit_hero,{})[mine(seat)[:hero][:id]]!=@turn && mine(1-seat)[:allies].include?(a) }.map { |a| a[:id] }
    when 'capped damage' then characters.flat_map { |c| (0..[funds(seat)+mine(seat).fetch(:card_discount,0),5].min).map { |x| "#{c[:id]}:#{x}" } }
    when 'one or two allies'
      ids=allies.map { |a| a[:id] }
      ids+ids.combination(2).map { |pair| pair.join(':') }
    when 'wounded hero' then @players.map { |pl| pl[:hero] }.select { |h| h.dig(:hero_combat_hit,seat)==@turn }.map { |h| h[:id] }
    when 'dwarf ally' then allies.select { |a| Duel::CARDS.dig(a[:name],'traits').to_s.split.include?('Dwarf') }.map { |a| a[:id] }
    when 'attacking ally' then allies.select { |a| @combat && a[:id]==@combat.first }.map { |a| a[:id] }
    when 'protecting ally' then allies.select { |a| @combat && a[:id]==@protecting_id && a[:id]==@combat.last }.map { |a| a[:id] }
    when 'damaged ally' then allies.select { |c| c[:damage].positive? }.map { |c| c[:id] }
    when 'friendly character' then field(seat).map { |c| c[:id] }
    when 'friendly ally' then mine(seat)[:allies].map { |c| c[:id] }
    when 'armor' then @players.flat_map { |p| p[:armor].map { |c| c[:id] } }
    when 'armor or weapon' then @players.flat_map { |p| (p[:armor]+p[:weapons]).select { |e| equipment_targetable?(e,seat) }.map { |e| e[:id] } }
    when 'ability permanent' then (@attachments+allies.select { |a| Duel::CARDS[a[:name]]['totem'] }).map { |c| c[:id] }
    when 'two optional characters'
      ids=characters.map { |unit| unit[:id] }
      ['no targets'] + ids + ids.permutation(2).map { |pair| pair.join(':') }
    when 'life arc pair'
      spell_targets({'target'=>'friendly ally'},seat).product(spell_targets({'target'=>'opposing ally'},seat)).map { |pair| pair.join(':') }
    when 'ally fighting hero'
      hero = mine(seat)[:hero][:id]
      @combat&.include?(hero) ? (@combat-[hero]).select { |id| @players.any? { |pl| pl[:allies].include?(find(id)) } } : []
    when 'attacker' then @combat ? [@combat.first] : []
    when 'another character' then (characters-[mine(seat)[:hero]]).map { |c| c[:id] }
    when 'cheap ability link'
      @chain.filter_map { |op,_,n,_,id| id if op=='play' && ability_card?(n) && Duel::CARDS[n]['cost']<=3 }
    when 'ability link'
      @chain.filter_map { |op,_,name,_,id| id if op == 'play' && ability_card?(name) }
    when 'none' then [nil]
    end
  end

  def attack_allowed?(attacker, defender)
    return false if defender[:cannot_be_attacked_turn]==@turn
    return false if attacker && attacker[:no_attack_until] && attacker[:no_attack_until]>=@turn
    return false if attacker && attacker[:only_attack_hero] && attacker[:only_attack_hero]!=defender[:id]
    return false if attacker && attacker[:only_attack_hero]==defender[:id] && attacker[:must_attack]!=@turn
    if attacker && defender
      seat=field(0).include?(attacker) ? 0 : 1
      return false if mine(seat)[:trapped]==@turn || attacker[:trapped]==@turn
      return false if mine(seat)[:shout_turn]==@turn && defender!=mine(1-seat)[:hero] && attack_allowed?(attacker,mine(1-seat)[:hero])

      return false if @attachments.any? { |a| a[:name]=='Mind Soothe' && a[:host]==attacker[:id] && defender==mine(a[:owner])[:hero] }
      return false if @attachments.any? { |a| a[:host]==attacker[:id] && ['Deep Freeze','Cyclone'].include?(a[:name]) }
      return false if attacker.fetch(:wing_clip,{}).fetch(defender[:id],nil)==@turn
      return false if attacker[:printed_name] || defender[:unattackable]==@turn
      if attacker[:mocked_turn]==@turn && defender[:id]!=attacker[:mocked_by]
        hero=find(attacker[:mocked_by])
        return false if hero && attack_allowed?(attacker,hero)
      end
      defending = @players.find { |p| (p[:allies]+[p[:hero]]).include?(defender) }
      return false if defending[:allies].any? { |a| a[:name]=='Lady Jaina Proudmoore' } && !@players.any? { |p| p[:hero].equal?(attacker) }
      forced = defending[:allies].select { |a| a[:name]=='Sarmoth' && !a[:keys].include?('Elusive') }
      return false unless forced.empty? || forced.include?(defender)
    end
    attacker && defender && !defender[:keys].include?('Elusive') && attacker[:ready] && !attacker[:frozen] &&
      !Duel::CARDS.dig(attacker[:name],'cannot_attack') &&
      !@attachments.any? { |a| a[:host] == attacker[:id] && a[:name] == 'Interest You in a Pint?' }
  end

  def forms(seat) = @attachments.select { |a| a[:owner]==seat && Duel::CARDS[a[:name]]['form'] }

  def queue_form_loss(seat)
    @chain << ['lose form',seat,nil,nil] if forms(seat).any? { |a| !['Travel Form','Moonkin Form','Flight Form'].include?(a[:name]) }
  end

  def remove_attachment(a)
    if a[:name]=='Megamorph'
      Array(a[:hosts]).each { |key| find(key)&.delete(:no_attack_until); find(key)&.delete(:no_powers) }
    end
    @attachments.delete(a)
    grave = mine(a.fetch(:original_owner,a[:owner]))[:grave]
    grave << a[:name]
    @chain << ['gumbo return',a.fetch(:original_owner,a[:owner]),grave.key(grave.last),nil] if a[:name]=='Goblin Gumbo'
    @chain << ['offer reclaim',a[:owner],grave.key(grave.last),nil] if Duel::CARDS[a[:name]]['reclaim']
  end


  def interrupt_link(id)
    index = @chain.index { |link| link[4]==id }
    return unless index
    link = @chain.delete_at(index)
    mine(link[1])[:grave] << link[2]
  end

  def resolve_set_spell(card, seat, name, id)
    p = mine(seat)
    multiple = ['two optional characters','life arc pair','chain targets','cleave targets','two ally clauses'].include?(card['target'])
    if TalentsAndTotems::TALENT_EFFECTS.include?(card['effect'])
      resolve_talent_spell(seat,name,id)
      p[:grave] << name unless name=='Cold Snap'
      store_ability_after_resolution(seat,name)
      return
    end
    valid = if card['target']=='control ally'
              find(id)
            elsif card['effect']=='sever'
              @players.any? { |pl| pl[:allies].include?(find(id)) }
            elsif ['variable damage','capped damage'].include?(card['target'])
              find(id.split(':').first)
            else
              multiple || ['armor and weapon','one or two allies'].include?(card['target']) || card['effect']=='shock and soothe' || spell_targets(card,seat).include?(id)
            end
    unless valid
      p[:grave] << name
      store_ability_after_resolution(seat,name)
      return
    end
    target = find(id)
    case card['effect']
    when 'kill command'
      pet,victim=id.split(':').map { |key| find(key) }
      damage([[victim,pet[:atk]]],source_seat:seat) if pet && victim
    when 'righteous defense'
      @combat[-1]=p[:hero][:id] if @combat
      target[:cannot_be_attacked_turn]=@turn if target
    when 'victory rush' then destroy_ally(target) if target
    when 'preparations' then p[:block_ally_attacks_until]=@turn+2
    when 'readiness' then p[:readiness_turn]=@turn
    when 'envenom'
      key,n=id.split('~')
      victim=find(key)
      if victim
        poisoned=@attachments.any? { |a| a[:host]==key && Array(Duel::CARDS[a[:name]]['search_tags']).include?('Poison') }
        hero_damage(seat,[[victim,n.to_i*(poisoned ? 2 : 1)]])
      end
    when 'megamorph'
      hosts=id.to_s.split(':').filter_map { |key| find(key) }
      @serial+=1
      @attachments<<{id:"P#{@serial}",name:'Megamorph',owner:seat,hosts:hosts.map { |unit| unit[:id] }}
      hosts.each { |unit| unit[:no_attack_until]=999999; unit[:no_powers]=@turn }
      synchronize_controls
    when 'silencing shot'
      hero_damage(seat,[[target,2]],combat_spell:true)
      if target==mine(1-seat)[:hero]
        mine(1-seat)[:no_abilities]=@turn
        candidates=@chain.select { |link| link[0]=='play' && ability_card?(link[2]) && link[3]==target[:id] }.map { |link| link[4] }
        card_decision(seat,name,candidates,optional:true) { |key| interrupt_link(key) }
      end
    when 'devastate'
      victim,weapon=id.split('~').map { |key| find(key) || portal_permanent(key) }
      if victim && weapon
        hero_damage(seat,[[victim,weapon_attack(p,weapon)]],combat_spell:true)
        victim[:must_attack]=@turn
        victim[:only_attack_hero]=p[:hero][:id]
      end
    when 'spell reflection'
      link=@chain.find { |current| current[4]==id }
      link[3]=mine(1-seat)[:hero][:id] if link
    when 'deadly brew'
      poisons=@attachments.select { |a| a[:host] && Array(Duel::CARDS[a[:name]]['search_tags']).include?('Poison') }
      card_decision(seat,name,poisons.map { |a| a[:id] }) do |key|
        poison=poisons.find { |a| a[:id]==key }
        index=p[:deck].index(poison[:name])
        if index
          resolve(['play',seat,p[:deck].delete_at(index),poison[:host]])
          p[:deck].shuffle!(random:@rng)
        end
      end
    when 'pick pocket'
      opponent=mine(1-seat)
      card_decision(seat,name,Duel::CARDS.reject { |_,data| data['token'] }.keys+Duel::HEROES) do |pick|
        opponent[:hand].count(pick).times { opponent[:grave]<<opponent[:hand].delete_at(opponent[:hand].index(pick)) }
      end
    when 'treasure chest'
      top=p[:deck].pop(3)
      card_decision(seat,name,top.uniq) do |pick|
        p[:hand]<<top.delete_at(top.index(pick))
        p[:deck].concat(top)
      end
    when 'frost funnel','jackknife','avenger shield'
      packets=id.split(':').each_with_index.filter_map do |key,index|
        unit=find(key)
        next unless unit && !protected_target?(seat,key)
        next if card['effect']=='jackknife' && index==1 && p[:weapons].none? { |w| Array(Duel::CARDS[w[:name]]['search_tags']).include?('Dagger') }
        if card['effect']=='avenger shield'
          unit[:ready]=false
          unit[:skip_ready]=true
        end
        [unit,card['effect']=='jackknife' ? 3 : 1]
      end
      hero_damage(seat,packets,freeze_targets:card['effect']=='frost funnel') unless packets.empty?
    when 'illumination discount'
      p[:illumination_discount]=p.fetch(:illumination_discount,0)+1
      draw_one(seat)
    when 'soul rend'
      opponent=mine(1-seat)
      card_decision(1-seat,name,opponent[:allies].map { |a| a[:id] }) do |key|
        ally=find(key)
        opponent[:allies].delete(ally)
        mine(ally.fetch(:owner,1-seat))[:hand] << printed_name(ally) unless Duel::CARDS.dig(printed_name(ally),'token')
        choose_discards(1-seat,1)
      end
    when 'life arc' then outland_life_arc(seat,id,true)
    when 'earth shock'
      hero_damage(seat,[[target,4]]) do
        owner=@players.index { |pl| pl[:hero].equal?(target) }
        if owner
          options=@chain.filter_map { |op,i,n,_,key| key if op=='play' && i==owner && ability_card?(n) }
          card_decision(seat,name,options,optional:true) { |key| interrupt_link(key) }
        end
      end
    when 'incinerate' then hero_damage(seat,[[target,target.fetch(:fire_ability_hits,{})[seat]==@turn ? 4 : 2]])
    when 'shadowfury'
      hero_damage(seat,mine(1-seat)[:allies].map { |ally| [ally,2] }) do |packets|
        packets.each do |unit,amount|
          next unless amount.positive?
          unit[:ready]=false
          unit[:skip_ready]=true
        end
      end
    when 'summon treants' then 3.times { resolve(['play',seat,'Treant',nil]) }
    when 'bloodlust','heroism'
      key = card['effect']=='bloodlust' ? :attacking_hero_bonus : :attacking_ally_bonus
      field(seat).each { |unit| unit[key] = unit.fetch(key,0)+2 }
    when 'dagger damage'
      daggers = p[:weapons].select { |w| Array(Duel::CARDS[w[:name]]['search_tags']).include?('Dagger') }
      hero_damage(seat,[[target,1+daggers.sum { |w| weapon_attack(p,w) }]])
    when 'redemption'
      entry = p[:grave].find { |n| p[:grave].key(n)==id }
      resolve(['play',seat,p[:grave].take(id),nil]) if entry && Duel::CARDS[entry]['cost']<=p[:resources].size
      draw_one(seat) unless @result
    when 'mass dispel'
      ids = @attachments.map { |a| a[:id] } + characters.select { |a| Duel::CARDS.dig(a[:name],'totem') }.map { |a| a[:id] }
      portal_choices(name,seat,ids) { |choices| choices.each { |key| destroy_ability(key) } }
    when 'break in action'
      ids = field(seat).select { |unit| unit[:ready] }.map { |unit| unit[:id] }
      portal_choices(name,seat,ids) do |choices|
        choices.each { |key| unit=find(key); unit[:ready]=false; heal(unit,2) }
      end
    when 'swiftshift'
      options=[:deck,:grave].flat_map { |zone| p[zone].uniq.select { |n| Duel::CARDS[n]['form'] }.map { |n| "#{zone} · #{n}" } }
      card_decision(seat,name,options+['Search deck without finding','Skip search']) do |pick|
        zone,n=pick.split(' · ',2)
        if n
          cards=p[zone.to_sym]
          p[:hand]<<cards.delete_at(cards.index(n))
          @log<<"#{name} reveals #{n}."
        end
        p[:deck].shuffle!(random:@rng) if zone=='deck' || pick=='Search deck without finding'
      end
    when 'stormstrike'
      p[:hero][:ready]=true
      weapons=p[:weapons].reject { |w| Duel::CARDS[w[:name]]['slot']=='Ranged' }
      card_decision(seat,name,weapons.map { |w| w[:id] }) { |key| portal_permanent(key)[:ready]=true }
      p[:stormstrike]=@turn
    when 'challenging shout' then mine(1-seat)[:shout_turn]=@turn
    when 'crushing blow'
      valid=spell_targets({'target'=>'armor or weapon'},seat)
      id.split(':').each { |key| destroy_equipment(key) if valid.include?(key) }
    when 'revenge', 'destroy ally' then destroy_ally(target)
    when 'cannibalize'
      entries=portal_graves.select { |_,_,n| Duel::CARDS[n]['type']=='ally' }
      portal_choices(name,seat,entries.map(&:first)) do |keys|
        keys.each { |key| _,g,n=entries.find { |row| row.first==key }; g.exile(g.key(n)) }
        heal(p[:hero],2*keys.size)
      end
    when 'holy shield'
      (p[:holy_shields] ||= []) << {source:id,remaining:5,turn:@turn}
    when 'divine shield'
      p[:hero][:prevent_damage]=true
      p[:hero][:untargetable]=@turn
      cleanse_attachments(seat,p[:hero][:id])
    when 'lobotomize'
      destroy_resource(id)
      if p[:hero][:keys].include?('Stealth') && (card=p[:deck].pop)
        p[:resources].unshift(String.new(card))
        p[:spent]+=1
      end
    when 'shadow bolt'
      (target[:shadow_bolts] ||= []) << @turn
      hero_damage(seat,[[target,3]])
    when 'face smash' then target[:smash_turn]=@turn
    when 'cleanse' then cleanse_attachments(seat,id)
    when 'skewer'
      card_decision(seat,name,p[:allies].map { |a| a[:id] }) { |key| ally_damage(seat,[[target,find(key)[:atk]]]) }
    when 'rise'
      @serial+=1
      @attachments << {id:"P#{@serial}",name:name,owner:seat,host:p[:hero][:id]}
      p[:hero][:damage]=0
      [hand_limit(seat)-p[:hand].size,0].max.times { draw_one(seat) }
      return
    when 'rapid fire'
      p[:rapid_fires] = p.fetch(:rapid_turn,nil)==@turn ? p[:rapid_fires]+1 : 1
      p[:rapid_turn] = @turn
    when 'psychic scream' then return_allies(1-seat,3)
    when 'blink'
      draw_one(seat)
      end_combat if @combat && @combat.last==p[:hero][:id]
    when 'stop draws' then @no_draw_turn = @turn
    when 'sever' then sacrifice_ally(field(0).include?(target) ? 0 : 1,target)
    when 'discount' then p[:card_discount] = p.fetch(:card_discount,0)+5
    when 'aimed shot'
      key,amount = id.split(':')
      hero_damage(seat,[[find(key),ranged_damage(seat,amount.to_i)]])
    when 'look four' then begin_reward(seat,name)
    when 'take the shot'
      weapon = p[:weapons].find { |w| Duel::CARDS[w[:name]]['slot']=='Ranged' }
      hero_damage(seat,[[target,ranged_damage(seat,1+(weapon ? weapon_attack(p,weapon) : 0))]])
    when 'binding heal'
      heal(p[:hero],5)
      heal(target,5)
    when 'natural selection'
      mode,key = id.split(':')
      amount = card.fetch('amount',3)
      mode == 'heal' ? heal(find(key),amount) : hero_damage(seat,[[find(key),amount]])
    when 'backstab'
      dagger = p[:weapons].find { |w| ['Scarlet Kris','Hypnotic Blade','Barman Shanker','Heartseeker','Fang of the Crystal Spider','Gift of the Elven Magi'].include?(w[:name]) }
      hero_damage(seat,[[target,3 + (dagger ? weapon_attack(p,dagger) : 0)]])
    when 'waylay'
      target[:ready] = false
      hero_damage(seat,[[target,target[:hp]]]) if p[:hero][:keys].include?('Stealth')
    when 'chain heal'
      id.to_s.split(':').each_with_index do |key, index|
        heal(find(key), 3-index) if find(key) && !protected_target?(seat,key)
      end
    when 'chain lightning','multi-shot','cleave' 
      melee = melee_weapon(p)
      cleave = 1 + (melee ? weapon_attack(p,melee) : 0)
      packets = id.to_s.split(':').each_with_index.filter_map do |key,i|
        [find(key),{'cleave'=>cleave,'multi-shot'=>ranged_damage(seat,2)}.fetch(card['effect'],3-i)] if find(key)
      end
      hero_damage(seat,packets) unless packets.empty?
    when 'shield points' then target[:shield] = target.fetch(:shield,0) + card.fetch('amount')
    when 'area hit'
      victims = card['opposing_only'] ? field(1-seat) : characters
      hero_damage(seat,victims.map { |c| [c,card.fetch('amount')] },bypass:card.fetch('unpreventable',false))
    when 'burn resources'
      player = id=='P1' ? 0 : 1
      exhausted = funds(player)
      mine(player)[:spent] += exhausted
      hero_damage(seat,[[mine(player)[:hero],exhausted]]) if exhausted.positive?
    when 'distract'
      mine(id=='P1' ? 0 : 1)[:allies].each { |ally| ally[:ready]=false; ally[:skip_ready]=true }
    when 'exhaust and hit'
      target[:ready] = false
      hero_damage(seat,[[target,card.fetch('amount')]])
    when 'destroy all allies','destroy damaged allies'
      victims = @players.flat_map { |pl| pl[:allies] }
      victims.select! { |ally| ally[:damage].positive? } if card['effect']=='destroy damaged allies'
      victims.each { |ally| destroy_ally(ally) }
    when 'arcane missiles'
      key,amount=id.split(':')
      hero_damage(seat,[[find(key),amount.to_i]]) if find(key)
    when 'arc of flame'
      keys=id.split(':')
      packets=keys.filter_map { |key| [find(key),keys.size==1 ? 4 : 2] if find(key) }
      hero_damage(seat,packets) unless packets.empty?
    when 'lay hands'
      heal(target,target[:damage])
      p[:spent]=p[:resources].size
      p[:skip_turns]=p.fetch(:skip_turns,0)+1
    when 'dagger ambush'
      weapons=p[:weapons].select { |w| Duel::CARDS[w[:name]]['search_tags'].to_a.include?('Dagger') }
      amounts=weapons.map { |w| weapon_attack(p,w) }.uniq
      if amounts.size>1
        card_decision(seat,name,amounts.map(&:to_s)) { |n| hero_damage(seat,[[target,5+n.to_i]]) }
      else
        hero_damage(seat,[[target,5+amounts.first.to_i]])
      end
    when 'kick'
      hero_damage(seat,[[target,2]]) do
        owner=@players.index { |pl| pl[:hero].equal?(target) }
        if owner
          links=@chain.filter_map { |op,s,n,_,key| key if op=='play' && s==owner && ability_card?(n) }
          card_decision(seat,name,links,optional:true) { |choice| interrupt_link(choice) }
        end
      end
    when 'inspect remove'
      hand=mine(1-seat)[:hand]
      card_decision(seat,name,hand.uniq) { |choice| mine(1-seat)[:grave].exiled << hand.delete_at(hand.index(choice)) }
    when 'thunder clap'
      hero_damage(seat,field(1-seat).map { |c| [c,1] }) do |packets|
        packets.each do |c,n|
          next unless n.positive?
          c[:atk]-=1
          c[:turn_bonus]=c.fetch(:turn_bonus,0)-1
        end
      end
    when 'arcane torrent'
      @chain.filter_map { |op,_,n,_,key| key if op=='play' && ability_card?(n) }.each { |key| interrupt_link(key) }
      mine(1-seat)[:no_abilities]=@turn
    when 'compel equipment'
      owner=id=='P1' ? 0 : 1
      card_decision(owner,name,equipment(mine(owner)).map { |e| e[:id] }) { |key| destroy_equipment(key) }
    when 'brainwash' then control_ally(target,seat,:permanent)
    when 'purloin'
      victim = mine(1-seat)
      cards = victim[:hand].uniq.select { |n| ability_card?(n) || %w[item weapon armor].include?(Duel::CARDS[n]['type']) }
      card_decision(seat,"Opponent's hand · "+victim[:hand].join(', '),cards.empty? ? ['Done'] : cards) do |choice|
        victim[:grave] << victim[:hand].delete_at(victim[:hand].index(choice)) if cards.include?(choice)
      end
    when 'ancestral spirit'
      entry = p[:grave].find { |e| p[:grave].key(e)==id }
      if entry && Duel::CARDS[entry]['cost']<=p[:resources].size
        resolve(['play',seat,p[:grave].take(id),nil])
        ally = p[:allies].last
        ally[:damage] = [ally[:hp]-1,0].max
      end
    when 'shock and soothe'
      first,second = id.split(':').map { |key| find(key) }
      if first
        hero_damage(seat,[[first,3]]) { heal(second,3) if second }
      elsif second
        heal(second,3)
      end
    when 'wing clip'
      (target[:wing_clip] ||= {})[p[:hero][:id]] = @turn
      hero_damage(seat,[[target,1]])
    when 'convalescence'
      heal(target,target[:damage])
      choices = @attachments.select { |a| a[:host]==id }.map { |a| a[:id] }
      card_decision(seat,name,choices,optional:true) { |choice| destroy_ability(choice) }
    when 'death backlash'
      hero_damage(seat,[[target,3]]) { p[:hero][:damage]+=3 if target[:damage]<target[:hp] }
    when 'destroy exhausted allies'
      @players.flat_map { |pl| pl[:allies] }.reject { |a| a[:ready] }.each { |a| destroy_ally(a) }
    when 'remove ally' then exile_ally(target)
    when 'exhaust opposition' then field(1-seat).each { |c| c[:ready]=false }
    when 'prevent outgoing combat' then target[:no_combat_out]=@turn
    when 'destroy controlled ally','destroy controlled ability'
      player = id=='P1' ? 0 : 1
      ally_choice = card['effect']=='destroy controlled ally'
      choices = mine(player)[:allies].select { |a| (ally_choice || Duel::CARDS.dig(a[:name],'totem')) && a[:indestructible]!=@turn }.map { |a| a[:id] }
      choices.concat(@attachments.select { |a| a[:owner]==player }.map { |a| a[:id] }) unless ally_choice
      card_decision(player,name,choices) { |choice| ally_choice ? destroy_ally(find(choice)) : destroy_ability(choice) }
    when 'temporary attack'
      target[:atk] += card.fetch('amount')
      target[:turn_bonus] = target.fetch(:turn_bonus,0) + card.fetch('amount')
    when 'ambush'
      id.split(':').each_with_index do |key,i|
        next unless (ally = find(key))
        amount = card.fetch('amount',1) * (i.zero? ? 1 : -1)
        ally[:atk] += amount
        ally[:turn_bonus] = ally.fetch(:turn_bonus,0) + amount
      end
    when 'defensive attack' then target[:defense_attack] = target.fetch(:defense_attack,0)+4
    when 'life tap' then 2.times { draw_one(seat) unless @result }
    when 'heal and draw'
      heal(target,card['amount'])
      draw_one(seat)
    when 'gouge and draw'
      target[:ready] = false
      target[:skip_ready] = true
      draw_one(seat)
    when 'hit','hit and draw','shock','mind damage','drain'
      hero_damage(seat,[[target,card['amount']]]) do |packets|
        dealt = packets.first.last
        case card['effect']
        when 'hit and draw' then draw_one(seat)
        when 'drain' then heal(p[:hero],dealt)
        when 'shock'
          target[:no_protection] = target[:frozen] = true if dealt.positive?
        when 'mind damage'
          owner = field(seat).include?(target) ? seat : 1-seat
          choose_discards(owner,dealt)
        end
      end
    when 'recover' then p[:hand] << p[:grave].take(id)
    when 'resurrect'
      entry = p[:grave].find { |e| p[:grave].key(e) == id }
      resolve(['play',seat,p[:grave].take(id),nil]) if Duel::CARDS[entry]['cost'] <= p[:resources].size
    when 'weapon boost' then p[:weapon_boost] = p.fetch(:weapon_boost,0) + 3
    when 'weapon damage'
      w = melee_weapon(p)
      attack = w ? weapon_attack(p,w) : 0
      hero_damage(seat,[[target,1+attack]])
    when 'pet rage'
      target[:atk] += 3
      target[:turn_bonus] = target.fetch(:turn_bonus,0)+3
      target[:prevent_damage] = true
    when 'ongoing'
      target[:ready] = false if name=='Bash'
      2.times { draw_one(seat) } if name=='Bloodrage'
      if name=='Maul'
        p[:hero][:atk] += 1
        p[:hero][:turn_bonus] = p[:hero].fetch(:turn_bonus,0)+1
      end
      @serial += 1
      @attachments << {id:"P#{@serial}",name:name,owner:seat,host:nil}
      @attachments.last[:counters]=3 if ['Inner Fire','Lightning Shield'].include?(name)
      if name=='Vanish'
        p[:vanish_turn]=@turn
        end_combat if @combat && @combat.last==p[:hero][:id]
      elsif name=='Stoneform'
        options=@attachments.select { |a| a[:host]==p[:hero][:id] }.map { |a| a[:id] }
        portal_choices(name,seat,options) { |ids| ids.each { |key| destroy_ability(key) } }
      end
      p[:hero][:untargetable]=@turn if name=='Veil of Night'
      hero_damage(seat,[[target,3]]) if name=='Claw'
      if name=='Forbidden Knowledge'
        (@forbidden_pools ||= {})[@attachments.last[:id]]=p[:deck].dup
        p[:deck].clear
      end
      limited = if card['ongoing_slot']
                  @attachments.select { |a| a[:owner]==seat && Duel::CARDS[a[:name]]['ongoing_slot']==card['ongoing_slot'] }
                elsif card['seal']
                  @attachments.select { |a| a[:owner]==seat && Duel::CARDS[a[:name]]['seal'] }
                else
                  card['form'] ? forms(seat) : @attachments.select { |a| name=='Aspect of the Hawk' && a[:owner]==seat && a[:name]==name }
                end
      if limited.size>1
        @conflict,@conflict_resume = limited,@phase
        @phase,@actor = :uniqueness,seat
      end
      return
    when 'rally' then @rallies[seat] += 1
    when 'attach'
      @serial += 1
      @attachments << {id: "P#{@serial}",name: name,owner: seat,host: id}
      @attachments.last[:wind]=3 if name=='Cyclone'
      control_ally(target,seat,:attachment,@attachments.last[:id]) if name=='Mind Control'
      controller = field(seat).include?(target) ? seat : 1-seat
      draw_one(controller) if name=='Arcane Intellect'
      choose_discards(controller,1) if name=='Shadow Word: Pain'
      target[:ready] = false if name == 'Entangling Roots'
      heal(target,card['initial_heal']) if card['initial_heal']
      hero_damage(seat,[[target,card['hit']]],bypass:card['unpreventable']) if card.fetch('hit',0).positive?
      return
    when 'heal' then heal(target,card['amount'])
    when 'party heal' then field(seat).each { |c| heal(c,card['amount']) }
    when 'unpreventable' then hero_damage(seat,[[target,card['amount']]],bypass:true)
    when 'draw'
      owner = id == 'P1' ? 0 : 1
      card['amount'].times { draw_one(owner) }
    when 'gouge'
      target[:ready] = false
      target[:skip_ready] = true
    when 'elusive', 'ferocity', 'ready protector'
      keyword = {'elusive'=>'Elusive','ferocity'=>'Ferocity','ready protector'=>'Protector'}.fetch(card['effect'])
      target[:ready] = true if keyword == 'Protector'
      unless Array(target[:temporary_keys]).include?(keyword)
        (target[:temporary_keys] ||= []) << keyword
        target[:keys] << keyword
      end
    when 'interrupt'
      interrupt_link(id)
    when 'dispel' then destroy_ability(id)
    when 'shatter' then destroy_equipment(id)
    when 'charge'
      target[:ready] = false
      draw_one(seat)
    when 'execute', 'rescue'
      owner = @players.find { |pl| pl[:allies].include?(target) }
      if card['effect']=='execute'
        destroy_ally(target)
      else
        owner[:allies].delete(target)
        mine(target.fetch(:owner,@players.index(owner)))[:hand] << printed_name(target)
      end
    when 'freeze' then hero_damage(seat,[[target,3]], freeze_targets: true)
    when 'frost nova' then hero_damage(seat,field(1-seat).map { |c| [c,1] }, freeze_targets: true)
    end
    p[:grave] << name
    store_ability_after_resolution(seat,name)
  end

  def draw_one(seat)
    return if @no_draw_turn == @turn || mine(seat)[:no_draw_turn]==@turn || @result
    if @attachments.any? { |a| a[:owner]==seat && a[:name]=='Forbidden Knowledge' }
      (@pending_draws ||= []) << seat
      return
    end
    card = mine(seat)[:deck].pop
    if card
      @players.each_with_index do |pl,owner|
        pl[:weapons].count { |w| w[:name]=="Jin'do's Judgement" }.times { battle_trigger(owner,"Jin'do's Judgement",seat) }
      end
    end
    card ? mine(seat)[:hand] << card : @result = "Player #{2-seat} wins by decking."
  end

  def choose_discards(seat,count)
    if @pending_draws&.include?(seat)
      @deferred_discard=[seat,count]
      return
    end
    return if count.zero? || mine(seat)[:hand].empty?
    @discard_remaining,@discard_resume = count,@phase
    @phase,@actor = :effect_discard,seat
  end

  def targeted_entry?(name)
    ['entry damage two','ping','ping hero','entry heal','inspect hand','bounce','recover ally','discard one'].include?(Duel::CARDS[name]['trigger_effect']) || Duel::CARDS[name]['trigger_effect'].start_with?('break ')
  end

  def entry_targets(name,seat=@actor)
    case Duel::CARDS[name]['trigger_effect']
    when 'recover ally' then spell_targets({'target'=>'buried ally'},seat)
    when 'discard one' then %w[P1 P2]
    when 'ping hero' then @players.map { |p| p[:hero][:id] }
    when 'entry damage two','ping','entry heal' then characters.map { |c| c[:id] }
    when 'bounce' then @players.flat_map { |p| p[:allies].map { |c| c[:id] } }
    when 'break ability' then spell_targets({'target'=>'ability permanent'},seat)
    when 'break wounded exhausted' then @players.flat_map { |pl| pl[:allies] }.select { |c| c[:damage].positive? && !c[:ready] }.map { |c| c[:id] }
    when 'inspect hand' then %w[P1 P2]
    when 'break allegiance' then @players.flat_map { |pl| pl[:allies] }.select { |a| Duel::CARDS[printed_name(a)]['cost']<=3 }.map { |a| a[:id] }
    when 'break readiness' then spell_targets({'target'=>'ally'},seat)
    when 'break armor' then @players.flat_map { |p| p[:armor].map { |c| c[:id] } }
    when 'break equipment' then @players.flat_map { |p| equipment(p).select { |e| equipment_targetable?(e,seat) }.map { |c| c[:id] } }
    end
  end

  def apply_entry(name,id)
    if Duel::CARDS[name]['trigger_effect']=='break allegiance'
      control_ally(find(id),@actor,:permanent)
    elsif Duel::CARDS[name]['trigger_effect']=='break readiness'
      find(id)[:ready]=false
    elsif Duel::CARDS[name]['trigger_effect']=='break ability'
      destroy_ability(id)
    elsif Duel::CARDS[name]['trigger_effect']=='break wounded exhausted'
      destroy_ally(find(id))
    elsif Duel::CARDS[name]['trigger_effect'] == 'recover ally'
      mine[:hand] << mine[:grave].take(id)
    elsif Duel::CARDS[name]['trigger_effect'] == 'bounce'
      c = find(id)
      owner = @players.find { |p| p[:allies].include?(c) }
      owner[:allies].delete(c)
      mine(c.fetch(:owner,@players.index(owner)))[:hand] << printed_name(c)
    else
      destroy_equipment(id)
    end
  end

  def resolve_trigger(seat,name,id)
    effect = Duel::CARDS[name]['trigger_effect']
    target = find(id)
    case effect
    when 'return self'
      if target
        @players.each { |player| player[:allies].delete(target) }
        mine(target.fetch(:owner,seat))[:hand] << printed_name(target)
      end
    when 'recover sentinel'
      grave=mine(seat)[:grave]
      if grave.include?(name)
        offer_payment(seat,name,1) { mine(seat)[:hand] << grave.delete_at(grave.index(name)) }
      end
    when 'resource from deck' then resource_from_deck(seat)
    when 'damage others' then ally_damage(seat,characters.reject { |c| c[:id]==id }.map { |c| [c,1] })
    when 'each player draws' then [@active,1-@active].each { |player| draw_one(player) unless @result }
    when 'heal all allies' then @players.flat_map { |pl| pl[:allies] }.each { |ally| heal(ally,ally[:damage]) }
    when 'summon token'
      resolve(['play',seat,Duel::CARDS.fetch(name).fetch('summons'),nil])
      mine(seat)[:allies].last[:summoner_id]=id
    when 'destroy idle' then destroy_ally(target) if target && target[:dealt_turn]!=@turn
    when 'venom'
      packets=characters.select { |c| c.dig(:venom,id)==@turn }.map { |c| [c,4] }
      ally_damage(seat,packets) unless packets.empty?
    when 'destroy attackers','meatwall'
      attacker=@combat && find(@combat.first)
      if target && attacker && @players.any? { |pl| pl[:allies].include?(attacker) } && @combat.last==id
        if effect=='meatwall'
          damage=target[:damage]
          target[:damage]=0
          ally_damage(seat,[[attacker,damage]]) if damage.positive?
        elsif target[:indestructible]!=@turn
          destroy_ally(target)
          destroy_ally(attacker)
        end
      end
    when 'quiet turn' then ally_damage(seat,[[mine(@active)[:hero],3]]) unless @last_damage_turn==@turn
    when 'fire nova'
      if target && target[:indestructible]!=@turn
        destroy_ally(target)
        ally_damage(seat,field(1-seat).map { |c| [c,3] })
      end
    when 'mana tide' then field(seat).size.times { draw_one(seat) }
    when 'inspect hand' then card_decision(seat,"Hand: "+mine(id=='P1' ? 0 : 1)[:hand].join(', '),['Done']) {}
    when 'find staff'
      deck=mine(seat)[:deck]
      options=deck.uniq.select { |n| Array(Duel::CARDS[n]['search_tags']).include?('Staff') }
      card_decision(seat,name,options+['Search without finding'],optional:true) do |choice|
        deck.shuffle!(random:@rng)
        if options.include?(choice)
          deck << deck.delete_at(deck.index(choice))
          @log << "#{name} reveals #{choice}."
        end
      end
    when 'reveal reward' then begin_reward(seat,name)
    when 'destroy if damaged' then destroy_ally(target) if target && target[:damage].positive?
    when 'entry damage two' then ally_damage(seat,[[target,2]]) if target
    when 'ready party member'
      card_decision(seat,name,field(seat).map { |c| c[:id] }) { |key| find(key)[:ready]=true }
    when 'entry heal' then heal(target,2) if target
    when 'make dwarf' then resolve(['play',seat,'Dwarf Warrior',nil])
    when 'discard one' then choose_discards(id=='P1' ? 0 : 1,1)
    when 'ready self' then target[:ready] = true if target
    when 'ready arms'
      mine(seat)[:hero][:ready] = true
      mine(seat)[:weapons].each { |w| w[:ready] = true }
    when 'heal self 1','heal self 2' then heal(target,effect[-1].to_i) if target
    when 'heal party 1','heal party 3' then field(seat).each { |c| heal(c,effect[-1].to_i) }
    when 'ping','ping hero' then ally_damage(seat,[[target,1]]) if target
    else
      return unless entry_targets(name,seat).include?(id)
      @entry_resume,@entry_name,@entry_target = @phase,name,id
      @phase,@actor = :optional_entry,seat
    end
  end

  def collect_triggers(step)
    @trigger_resume = step
    @trigger_groups = [@active,1-@active].map do |seat|
      events = armor_triggers(step,seat) + ongoing_events(step,seat)
      if step==:end
        due = @delayed_returns.select { |owner,_| owner==seat }
        @delayed_returns -= due
        due.each { |_,key| events << {id:key,link:['delayed return',seat,key,nil]} }
      end
      if step == :ready && seat == @active
        @attachments.each do |a|
          next unless a[:owner] == seat
          if Duel::CARDS[a[:name]]['start_heal']
            events << {id:a[:id],link:['start heal',seat,a[:name],a[:host]]}
          end
          next unless Duel::CARDS[a[:name]]['tick']
          events << {id:a[:id], link:['periodic damage',seat,a[:name],a[:host]]}
        end
      end
      if step == :end
        @attachments.select { |a| a[:owner]==seat && Duel::CARDS[a[:name]]['end_heal'] }.each do |a|
          events << {id:a[:id],link:['periodic heal',seat,a[:name],a[:host]]}
        end
      end
      mine(seat)[:allies].each do |a|
        if step==:end && a[:name]=='Peasant'
          events << {id:a[:id],link:['expire peasant',seat,a[:id],nil]}
        elsif step==:ready && seat==@active && a[:name]=='Tooga' && !a[:return_triggered]
          a[:return_triggered] = true
          events << {id:a[:id],link:['return Tooga',seat,a[:id],nil]}
        end
        timing = Duel::CARDS.dig(a[:name],'outland_timing')
        due = (step==:ready && (timing=='each start' || (timing=='own start' && seat==@active))) ||
              (step==:end && timing=='own end' && seat==@active) ||
              (step==:attack && timing=='attacks' && @combat.first==a[:id])
        events << {id:a[:id],link:['outland timing',seat,a[:name],a[:id]]} if due
        timing = Duel::CARDS.dig(a[:name],'trigger')
        fires = case step
                when :ready then timing == 'each start' || (timing == 'own start' && seat == @active)
                when :end then timing=='each end' || (timing == 'own end' && seat == @active)
                when :attack then (timing == 'enemy attack' && seat != @active) || (timing == 'attacks' && @combat.first == a[:id])
                when :defend then timing == 'defend' && @combat.last == a[:id]
                end
        fires = false if a[:name]=='Bitties' && a[:damage].zero?
        events << {id:a[:id],link:['ally trigger',seat,a[:name],a[:id]]} if fires
      end
      [seat,events]
    end
    @waiting_ticks = []
    continue_triggers
  end

  def continue_triggers
    loop do
      enqueue_tick(@waiting_ticks.first) if @waiting_ticks.size == 1
      return if @phase==:card_choice
      return @phase = :order_triggers unless @waiting_ticks.empty?
      if @trigger_groups.empty?
        window(@trigger_resume)
        return choose_totem_targets
      end
      @actor,@waiting_ticks = @trigger_groups.shift
    end
  end

  def enqueue_tick(event)
    @waiting_ticks.delete(event)
    link=event[:link].dup
    link[6]=event[:id] if event[:id].to_s.match?(/\A[AHEP]\d+\z/)
    if link[0]=='announce doom'
      ids=spell_targets({'target'=>'opposing ally'},link[1])
      return if ids.empty?
      if ids.size==1
        @chain<<['battle trigger',link[1],'doom destroy',ids.first]
      else
        card_decision(link[1],'Doomguard · Choose an opposing ally',ids) do |id|
          @chain<<['battle trigger',link[1],'doom destroy',id]
          continue_triggers
        end
      end
    else
      @chain << link
    end
  end
end
