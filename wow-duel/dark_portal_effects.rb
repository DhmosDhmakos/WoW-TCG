module DarkPortalEffects
  def portal_attachments(seat,name)
    @attachments.select { |a| a[:owner]==seat && a[:name]==name }
  end

  def defending_ready?(seat)
    @combat && @combat.last==mine(seat)[:hero][:id] && mine(seat)[:hero][:ready]
  end

  def spell_targets(card,seat)
    p=mine(seat)
    funds_left=funds(seat)+p.fetch(:card_discount,0)
    case card['target']
    when 'trap payment','trap attacker'
      costs=[]
      costs << 'resources' if funds_left>=play_cost(card)
      costs << 'exhaust hero' if defending_ready?(seat)
      return costs if card['target']=='trap payment'
      @combat ? costs.map { |cost| "#{@combat.first}~#{cost}" } : []
    when 'hero threat'
      ids=@chain.filter_map { |op,_,n,t,id| id if op=='play' && ability_card?(n) && t.to_s.split(/[:~]/).include?(p[:hero][:id]) }
      ids << 'withdraw' if @combat && @combat.last==p[:hero][:id]
      ids
    when 'burn cost'
      spell_targets({'target'=>'character'},seat).product(resource_ids(seat)).map { |pair| pair.join('~') }
    when 'paid division','combo division','fury counters'
      max=card['target']=='combo division' ? [5,p[:grave].count { |n| grave_combo?(seat,n) }].min : funds_left-play_cost(card)
      max=0 if card['target']=='paid division' && spell_targets({'target'=>'ally'},seat).empty?
      (0..max).map(&:to_s)
    else super
    end
  end

  def allocate_damage(link,seat,remaining,ids,allocation={})
    if remaining.zero?
      link[3]=allocation.map { |key,n| "#{key}=#{n}" }.join('~')
      return
    end
    card_decision(seat,'Choose a damage target',ids) do |key|
      amounts=ids.size==1 ? [remaining] : (1..remaining).to_a
      card_decision(seat,'Damage to this target',amounts.map(&:to_s)) do |amount|
        n=amount.to_i
        allocate_damage(link,seat,remaining-n,ids-[key],allocation.merge(key=>n))
      end
    end
  end

  def resolve_set_spell(card,seat,name,id)
    p=mine(seat)
    case card['effect']
    when 'divide'
      packets=id.to_s.split('~').filter_map do |entry|
        key,n=entry.split('=')
        [find(key),n.to_i] if find(key) && !protected_target?(seat,key)
      end
      unless packets.empty?
        hero_damage(seat,packets)
        packets.each { |unit,amount| unit[:no_powers]=@turn if name=="Dragon's Breath" && amount.positive? }
      end
      packets=id.to_s.split('~').filter_map do |entry|
        key,n=entry.split('=')
        [find(key),n.to_i] if find(key) && !protected_target?(seat,key)
      end
      hero_damage(seat,packets) unless packets.empty?
    when 'shiv'
      hero_damage(seat,[[find(id),1]],combat_spell:true) if find(id)
    when 'freezing trap'
      @serial+=1
      @attachments<<{id:"P#{@serial}",name:name,owner:seat,host:id}
      end_combat if @combat&.first==id
    when 'frost trap'
      end_combat if @combat
      mine(1-seat)[:trapped]=@turn
    when 'escape artist'
      id=='withdraw' ? (end_combat if @combat && @combat.last==p[:hero][:id]) : interrupt_link(id)
    when 'steal'
      if (a=portal_permanent(id))
        if @attachments.include?(a)
          a[:original_owner] ||= a[:owner]
          a[:owner]=seat
          if a[:name]=='Mind Control' && find(a[:host])
            control_ally(find(a[:host]),seat,:attachment,a[:id])
          end
          if find(a[:host])
            others=characters.map { |c| c[:id] }-[a[:host]]
            card_decision(seat,'Attach to another character',others,optional:true) do |key|
              old=find(a[:host])
              old[:controls]&.reject! { |e| e[:source]==a[:id] } if old && a[:name]=='Mind Control'
              a[:host]=key
              control_ally(find(key),seat,:attachment,a[:id]) if a[:name]=='Mind Control' && !find(key).equal?(p[:hero]) && !find(key).equal?(mine(1-seat)[:hero])
            end
          end
        elsif Duel::CARDS[a[:name]]['totem']
          control_ally(a,seat,:permanent)
        end
      end
    when 'shadowburn'
      if (target=find(id))
        (target[:shadowburn] ||= []) << [seat,@turn]
        hero_damage(seat,[[target,4]])
      end
    when 'echoes'
      @revivals=[@active,1-@active].flat_map do |owner|
        pl=mine(owner)
        @log << "P#{owner+1} reveals #{pl[:deck].join(', ')}."
        allies,rest=pl[:deck].partition { |n| Duel::CARDS[n]['type']=='ally' }
        pl[:deck]=rest.shuffle(random:@rng)
        allies.map { |n| [owner,n] }
      end
      continue_revivals
    when 'overturn'
      p[:deck].reverse!
      p[:face_up_deck]=!p[:face_up_deck]
    else
      if name=='Immolation Trap'
        return p[:grave]<<name unless @combat && @combat.first==id && find(id)
        return super(card.merge('target'=>'character'),seat,name,id)
      elsif name=='Blood Fury'
        super(card.merge('target'=>'none'),seat,name,nil)
        @attachments.last[:counters]=id.to_i
        return
      end
      return super
    end
    p[:grave]<<name
  end

  def portal_power_options(a,p,seat)
    budget=funds(seat)
    case a[:name]
    when 'Seal of Command' then spell_targets({'target'=>'exhausted character'},seat) if budget>=1
    when 'Seal of the Crusader' then [nil] if budget>=1
    when 'Mana Shield' then (0..budget).map(&:to_s) if a[:ready]!=false
    when 'Fel Domination' then [nil]
    when 'Boat to Booty Bay'
      if seat==@active && a[:ready]!=false
        p[:allies].map { |c| c[:id] }+['Return allies']
      end
    when 'Draenei Survivor' then [nil] if p[:hero][:ready]
    when 'High Priestess Tyrande Whisperwind'
      p[:allies].select { |c| Duel::CARDS[c[:name]]['traits']=='Wisp' }.map { |c| c[:id] } if budget>=1
    when 'Koringar the Heavy' then [nil] if budget>=3
    when 'Anathema','Benediction' then [nil] if p[:hero][:ready]
    else super
    end
  end

  def pay_additional_power(key,choice)
    a=portal_permanent(key)
    name=a[:name]
    case name
    when 'Seal of Command','Seal of the Crusader'
      mine[:spent]+=1
      remove_attachment(a)
    when 'Mana Shield'
      mine[:spent]+=choice.to_i
      a[:ready]=false
    when 'Fel Domination'
      choice=a[:counters].to_i.to_s
      remove_attachment(a)
    when 'Boat to Booty Bay'
      a[:ready]=false
      if choice=='Return allies'
        choice=nil
        remove_attachment(a)
        name='Return boat passengers'
      end
    when 'Draenei Survivor'
      mine[:hero][:ready]=false
      mine[:allies].delete(a)
    when 'High Priestess Tyrande Whisperwind'
      mine[:spent]+=1
      destroy_ally(find(choice))
    when 'Koringar the Heavy' then mine[:spent]+=3
    when 'Anathema','Benediction' then mine[:hero][:ready]=false
    else return super
    end
    ["#{name}~#{key}",choice]
  end

  def resolve_additional_power(seat,origin,choice)
    name,key=origin.split('~')
    p=mine(seat)
    case name
    when 'Seal of Command' then hero_damage(seat,[[find(choice),4]]) if find(choice) && !find(choice)[:ready]
    when 'Seal of the Crusader' then p[:hero][:attacking_bonus]=p[:hero].fetch(:attacking_bonus,0)+2
    when 'Mana Shield' then p[:mana_shield]=p.fetch(:mana_shield,0)+choice.to_i
    when 'Fel Domination'
      pets=p[:hand].uniq.select { |n| Duel::CARDS[n]['pet'] && Duel::CARDS[n]['cost']<=choice.to_i }
      card_decision(seat,name,pets,optional:true) { |n| resolve(['play',seat,p[:hand].delete_at(p[:hand].index(n)),nil]) }
    when 'Boat to Booty Bay'
      if (ally=p[:allies].find { |a| a[:id]==choice })
        passenger=exile_ally(ally)
        ((@boat_exiles ||= {})[key] ||= []) << passenger if passenger && portal_permanent(key)
      end
    when 'Return boat passengers'
      passengers=@boat_exiles&.delete(key) || []
      passengers.each do |owner,entry|
        mine(owner)[:grave].exiled.delete_if { |card| card.equal?(entry) }
        (@revivals ||= []) << [seat,entry,owner]
      end
      continue_revivals
    when 'Draenei Survivor' then draw_one(seat)
    when 'High Priestess Tyrande Whisperwind' then ally_damage(seat,field(1-seat).map { |c| [c,1] })
    when 'Koringar the Heavy'
      ally=find(key)
      ally[:copied_powers]=true if ally
    when 'Anathema','Benediction'
      i=p[:grave].index(name=='Anathema' ? 'Benediction' : 'Anathema')
      resolve(['play',seat,p[:grave].delete_at(i),nil]) if i
    else super
    end
  end

  def portal_immortal?(seat,c)
    p=mine(seat)
    hero=c.equal?(p[:hero])
    return true if hero && p[:items].any? { |e| e[:name]=='Ring of the Unliving' }
    undead=hero ? ['Kayleitha','Omedus the Punisher','Morganis Blackvein','Pagatha Soulbinder'].include?(c[:name]) : Duel::CARDS[printed_name(c)]['traits'].to_s.split.include?('Undead')
    undead && p[:allies].any? { |a| a[:name]=='Queen Sylvanas Windrunner' && !a.equal?(c) }
  end

  def late_portal_events(step,seat)
    p=mine(seat)
    assets=p[:allies]+equipment(p)+@attachments.select { |a| a[:owner]==seat }
    assets.filter_map do |a|
      name=a[:name]
      due=case name
          when 'Fel Domination','Spirit Guide','Touch of Chaos' then step==:ready && seat==@active
          when 'Lokholar the Ice Lord' then step==:ready && seat!=@active
          when "Jin'do's Evil Eye" then step==:ready
          when 'Doomguard' then step==:end && seat==@active
          end
      if due
        op=name=='Doomguard' ? 'announce doom' : 'battle trigger'
        {id:a[:id],link:[op,seat,name,a[:id]]}
      end
    end
  end

  def ready_crusader(seat)
    p=mine(seat)
    weapons=p[:weapons].reject { |w| Duel::CARDS[w[:name]]['slot']=='Ranged' }
    card_decision(seat,'Ready your hero and a melee weapon',weapons.empty? ? ['Ready hero'] : weapons.map { |w| w[:id] },optional:true) do |key|
      p[:hero][:ready]=true
      portal_permanent(key)[:ready]=true if portal_permanent(key)
    end
  end

  def late_portal_damage(target,amount,seat,hero,attacker)
    victim=field(0).include?(target) ? 0 : 1
    pl=mine(victim)
    if @combat_damage && target==pl[:hero]
      portal_attachments(victim,'Earth Shield').each { |a| battle_trigger(victim,a[:name],a[:id]) }
      battle_trigger(seat,'Najan Spiritbinder',targets:spell_targets({'target'=>'ability permanent'},seat)) if attacker&.dig(:name)=='Najan Spiritbinder'
    end
    if amount>0 && @resolving_card&.dig(:name)=='Garrote'
      pl[:no_abilities]=@turn
    end
    if target==pl[:hero]
      portal_attachments(victim,'Berserking').each { |a| battle_trigger(victim,'berserk counter',a[:id]) }
      if target[:damage]>=target[:hp]
        pl[:items].count { |e| e[:name]=='Ring of the Unliving' }.times { battle_trigger(victim,'Ring of the Unliving',amount) }
      end
    elsif target[:name]=='Stitches'
      battle_trigger(victim,'Stitches',[target[:id],amount])
    end
    return unless hero && seat
    p=mine(seat)
    if @resolving_card&.dig(:ability) && @damage_school=='shadow'
      p[:weapons].count { |w| w[:name]=='Anathema' }.times { battle_trigger(seat,'anathema discard',victim) }
    end
    if @combat_damage || @spell_combat
      (target[:hero_combat_hit] ||= {})[seat]=@turn
      portal_attachments(seat,'Seal of the Crusader').each { battle_trigger(seat,'crusader ready') } unless p[:first_combat_damage]==@turn
      p[:first_combat_damage]=@turn
    end
    return unless @combat_damage && @striking[seat]
    if pl[:allies].include?(target)
      portal_attachments(seat,'Blade Flurry').each do
        battle_trigger(seat,'Blade Flurry',amount,targets:characters.reject { |c| c==target }.map { |c| c[:id] })
      end
    end
    portal_attachments(seat,'Seal of Blood').each { battle_trigger(seat,'Seal of Blood',target[:id]) }
    melee=Array(@strike_weapons&.dig(seat)).reject { |w| Duel::CARDS[w[:name]]['slot']=='Ranged' }
    if melee.any? && p[:first_melee_strike]!=@turn
      total=melee.sum { |w| Duel::CARDS[w[:name]]['strike'] }
      portal_attachments(seat,'Shamanistic Rage').each { battle_trigger(seat,'Shamanistic Rage',total) }
      p[:first_melee_strike]=@turn
    end
    weapon=@striking[seat]
    battle_trigger(seat,weapon[:name],weapon[:id]) if weapon[:name]=="Zin'rokh, Destroyer of Worlds"
  end

  def exhaust_resources_or_equipment(seat,left)
    p=mine(seat)
    ids=equipment(p).map { |e| e[:id] }+resource_ids(seat)
    return if left.zero? || ids.empty?
    card_decision(seat,'Choose equipment or a resource to destroy',ids) do |key|
      equipment_id?(key) ? destroy_equipment(key) : destroy_resource(key)
      exhaust_resources_or_equipment(seat,left-1)
    end
  end

  def resolve_battle_trigger(seat,name,detail)
    p=mine(seat)
    case name
    when 'shadowburn resource' then resource_from_deck(seat)
    when 'Hogger reward' then 2.times { draw_one(seat) }
    when 'make wisp' then resolve(['play',seat,'Wisp Token',nil])
    when 'crusader ready' then ready_crusader(seat)
    when 'anathema discard' then choose_discards(detail,1)
    when 'berserk counter','Fel Domination'
      a=portal_permanent(detail)
      a[:counters]=a[:counters].to_i+1 if a
    when 'Berserking'
      a=portal_permanent(detail)
      if a
        n=a.delete(:counters).to_i
        if @combat && @combat.first==p[:hero][:id]
          p[:hero][:atk]+=n
          p[:hero][:berserk_combat]=p[:hero].fetch(:berserk_combat,0)+n
        end
      end
    when 'Arcane Power'
      offer_payment(seat,name,1) { bonuses=(p[:arcane_links] ||= {}); bonuses[detail]=bonuses.fetch(detail,0)+1 }
    when 'Spiritual Attunement' then offer_payment(seat,name,1) { draw_one(seat) }
    when 'Blade Flurry'
      key,n=detail.split(':')
      target=find(key)
      card_decision(seat,name,['Deal damage'],optional:true) { hero_damage(seat,[[target,n.to_i]]) } if target
    when 'Stitches'
      key,n=detail
      g=p[:grave]
      ids=g.select { |c| Duel::CARDS[c]['type']=='ally' }.map { |c| g.key(c) }
      select_exact(seat,name,ids,[n,ids.size].min) do |keys|
        keys.each { |k| g.exile(k) }
        a=find(key)
        a[:damage]=[0,a[:damage]-keys.size].max if a
      end
    when 'Doomguard'
      choices=field(seat).reject { |c| c[:id]==detail }
      victim=choices.sample(random:@rng)
      if victim && victim==p[:hero]
        @result="Player #{2-seat} wins by hero destruction." unless portal_immortal?(seat,victim)
      elsif victim
        destroy_ally(victim)
      end
    when 'doom destroy' then destroy_ally(find(detail)) if find(detail)
    when 'Lokholar the Ice Lord'
      damage(field(1-seat).map { |c| [c,2] },source_seat:seat) do |packets|
        packets.each { |c,n| c[:trapped]=@turn if n.positive? }
      end
    when 'Spirit Guide'
      if (a=find(detail)) && p[:allies].delete(a)
        choices=Duel::CARDS.keys.reject { |n| Duel::CARDS[n]['token'] }
        card_decision(seat,'Choose a card from the collection',choices) { |n| @log<<"Spirit Guide reveals #{n}."; p[:hand]<<n }
      end
    when "Jin'do's Evil Eye"
      card_decision(1-@active,'Name a card',Duel::CARDS.keys.reject { |n| Duel::CARDS[n]['token'] }) { |n| (@forbidden_names ||= [])<<n; @log<<"#{n} cannot be played this turn." }
    when "Nyn'jah"
      id,source=detail.split(':')
      target=portal_permanent(id)
      if target && equipment(mine(1-seat)).include?(target)
        card_decision(seat,'Ready the equipment?',['Ready','Leave as is']) do |pick|
          target[:ready]=true if pick=='Ready'
          zone=[:armor,:items,:weapons].find { |z| mine(1-seat)[z].include?(target) }
          if zone && p[:allies].any? { |a| a[:id]==source }
            mine(1-seat)[zone].delete(target)
            target[:previous_controller]=1-seat
            target[:controller_source]=source
            p[zone]<<target
          end
        end
      end
    when 'Touch of Chaos'
      w=portal_permanent(detail)
      if w && w[:removed]&.any?
        p[:hand]<<w[:removed].delete_at(@rng.rand(w[:removed].size))
      end
    when 'Ring of the Unliving' then exhaust_resources_or_equipment(seat,detail)
    when "Zin'rokh, Destroyer of Worlds"
      @attachments.dup.each { |a| remove_attachment(a) }
      @players.each_with_index do |pl,i|
        pl[:allies].dup.each { |a| destroy_ally(a) }
        equipment(pl).reject { |e| e[:id]==detail }.each { |e| destroy_equipment(e[:id]) }
        resource_ids(i).each { |k| destroy_resource(k) }
      end
    when 'Thunderfury, Blessed Blade of the Windseeker'
      choose_thunder_targets(seat,characters.map { |c| c[:id] },[])
    else super
    end
  end

  def select_exact(seat,name,options,count,selected=[],&done)
    return done.call(selected) if count.zero?
    return done.call(selected+options) if count==options.size
    card_decision(seat,name,options) { |k| select_exact(seat,name,options-[k],count-1,selected+[k],&done) }
  end

  def choose_thunder_targets(seat,options,chosen)
    if chosen.size==5 || options.empty?
      return hero_damage(seat,chosen.each_with_index.map { |id,i| [find(id),5-i] }) unless chosen.empty?
      return
    end
    card_decision(seat,'Choose a character for '+(5-chosen.size).to_s+' damage',options+['Done']) do |key|
      if key=='Done'
        hero_damage(seat,chosen.each_with_index.map { |id,i| [find(id),5-i] }) unless chosen.empty?
      else
        choose_thunder_targets(seat,options-[key],chosen+[key])
      end
    end
  end

  def portal_conflict(p)
    pets=p[:allies].select { |a| Duel::CARDS[a[:name]]['pet'] }
    allowed=1+p[:allies].count { |a| a[:name]=='Goldenmoon' }
    duplicates=pets.group_by { |a| a[:name] }.values.find { |group| group.size>1 }
    return duplicates if duplicates
    return pets if pets.size>allowed
    equipment_conflict(p)
  end

  def dual_wield?(p)
    return true if p[:weapons].any? { |w| ['Timeslicer',"Latro's Shifting Sword","Warp Splinter's Thorn"].include?(w[:name]) }
    @attachments.any? { |a| a[:owner]==@players.index(p) && a[:name]=='Dual Wield' }
  end

  def restore_borrowed_equipment
    @players.each_with_index do |p,i|
      [:armor,:items,:weapons].each do |zone|
        p[zone].dup.each do |e|
          next unless e[:controller_source] && p[:allies].none? { |a| a[:id]==e[:controller_source] }
          e.delete(:controller_source)
          mine(e.delete(:previous_controller))[zone]<<p[zone].delete(e)
        end
      end
    end
  end

  def check_hogger_departures
    return unless @hogger_rewards
    @hogger_rewards.delete_if do |key,seat|
      absent=!find(key)
      battle_trigger(seat,'Hogger reward') if absent
      absent
    end
  end

  def borrow_power(ally,name)
    original=ally[:name]
    @borrowing=true
    ally[:borrow_original]=original
    ally[:name]=name
    yield
  ensure
    ally[:name]=original
    ally.delete(:borrow_original)
    @borrowing=false
  end

  def borrowed_moves
    mine[:allies].flat_map do |a|
      next [] unless a[:copied_powers]
      names=@players.flat_map { |pl| pl[:allies].map { |c| c[:name] } }.uniq
      (names-['Koringar the Heavy']).flat_map do |name|
        borrow_power(a,name) do
          (ally_moves+additional_power_moves+final_power_moves+battle_power_moves).filter_map do |move|
            op,key,argument=move.split('|',3)
            "borrow #{op}|#{key}|#{[name,argument].compact.join('~')}" if key==a[:id]
          end
        end
      end
    end
  end
end
