module DamageEvents
  def hero_damage(seat, packets, **options, &after_damage)
    damage(packets,source_seat:seat,hero_source:true,**options,&after_damage)
  end

  def ally_damage(seat, packets)
    damage(packets,source_seat:seat)
  end

  def damage_event(target,amount)
    return if amount.zero?
    @last_damage_turn=@turn
    if @combat_damage
      other = @combat.map { |key| find(key) }.find { |c| !c.equal?(target) }
      seat = field(0).include?(other) ? 0 : 1
      hero = mine(seat)[:hero].equal?(other)
    else
      seat,hero = @damage_source
    end
    damage_source=other || (hero && !seat.nil? ? mine(seat)[:hero] : find(@resolving_card&.dig(:source)))
    if damage_source
      victim=field(0).include?(target) ? 0 : 1
      @attachments.each do |a|
        if a[:name]=='Thorns' && (@combat_damage || @spell_combat) && a[:host]==target[:id]
          battle_trigger(victim,'Thorns',[target[:id],damage_source[:id]])
        elsif a[:name]=='Lightning Shield' && a[:owner]==victim && target==mine(victim)[:hero]
          battle_trigger(victim,'Lightning Shield',[a[:id],damage_source[:id]])
        end
      end
    end
    late_portal_damage(target,amount,seat,hero,other)
    battle_damage_triggers(target,amount,other)
    return unless seat
    p = mine(seat)
    p[:hero_hit_ally_turn]=@turn if hero && (@combat_damage || @spell_combat) && !@players.any? { |pl| target.equal?(pl[:hero]) }
    p[:fatal_combat_turn]=@turn if hero && (@combat_damage || @spell_combat) && @players.any? { |pl| pl[:allies].include?(target) } && target[:damage]>=target[:hp]
    ongoing_combat_damage(seat,other,target,hero) if @combat_damage
    battle_trigger(seat,'Vestia Abiectus') if @combat_damage && other&.dig(:name)=='Vestia Abiectus'
    portal_grave_trigger(seat,'Leeza, Tomb Robber') if @combat_damage && other&.dig(:name)=='Leeza, Tomb Robber'
    p[:ally_hit_hero] = true if !hero && target.equal?(mine(1-seat)[:hero])
    if @combat_damage && !hero && Duel::CARDS.dig(other[:name],'traits').to_s.split.include?('Spider') && p[:allies].any? { |a| a[:name]=='Wilba' } && !mine(1-seat)[:hero].equal?(target)
      @chain << ['destroy damaged ally',seat,target[:id],nil]
    end
    if @combat_damage && !hero
      (target[:venom] ||= {})[other[:id]]=@turn if other[:name]=='Venomstrike'
      other[:dealt_turn]=@turn
      if target[:id]==@combat.last
        if target.equal?(mine(1-seat)[:hero])
          p[:allies].count { |a| a[:name]=='Master Mathias Shaw' }.times { battle_trigger(seat,'Master Mathias Shaw') }
        elsif other[:name]=='Kallipssa'
          battle_trigger(seat,'Kallipssa')
        end
      end
      (other[:hit_hero] ||= {})[target[:id]]=@turn if target.equal?(mine(1-seat)[:hero])
      battle_trigger(seat,'Aleyah Dawnborn',amount) if p[:aleyah_turn]==@turn
      if other[:name]=='Brigg' && target[:previous_damage].positive? && !mine(1-seat)[:hero].equal?(target)
        @chain << ['destroy damaged ally',seat,target[:id],nil]
      end
      if target.equal?(mine(1-seat)[:hero]) && target[:id]==@combat.last
        @chain << ['draw trigger',seat,other[:name],nil] if other[:name]=='Randipan'
        @chain << ['combat discard',seat,1-seat,nil] if other[:name]=='Samuel Grey'
      elsif other[:name]=='Zy’lah Manslayer' && !target.equal?(mine(1-seat)[:hero])
        @chain << ['ally trigger',seat,other[:name],other[:id]]
      end
    end
    if hero && p[:cold_blood]==@turn && !@players.any? { |pl| pl[:hero].equal?(target) }
      @chain << ['destroy damaged ally',seat,target[:id],nil]
    end
    if @combat_damage && other&.dig(:name)=='Shadowfiend' && target.equal?(mine(1-seat)[:hero])
      battle_trigger(seat,'Shadowfiend resource')
    end
    return unless hero
    (target[:fire_ability_hits] ||= {})[seat]=@turn if @damage_school=='fire' && @resolving_card&.dig(:ability)
    portal_attachments(seat,'Prowl').each { |a| battle_trigger(seat,'return prowl',a[:id]) }
    p[:fire_turn]=@turn if @damage_school=='fire'
    @attachments.select { |a| a[:owner]==seat && ['Veil of Night','Vanish'].include?(a[:name]) }.each { |a| battle_trigger(seat,'expire attachment',a[:id]) }
    @attachments.select { |a| a[:name]=='Stealth' && a[:owner]==seat }.each do |a|
      @chain << ['break stealth',seat,a[:id],nil] unless @chain.include?(['break stealth',seat,a[:id],nil])
    end
    return unless @combat_damage
    ally = !@players.any? { |pl| pl[:hero].equal?(target) }
    if ally && p[:armor].any? { |a| a[:name]=='Devilsaur Leggings' }
      @chain << ['destroy damaged ally',seat,target[:id],nil]
    end
    heal(p[:hero],amount) if p[:weapons].any? { |w| w[:name]=='Wraith Scythe' }
    if !ally && p[:weapons].any? { |item| item[:name]=='Fang of the Crystal Spider' }
      @chain << ['fang restriction',seat,1-seat,nil]
    end
    portal_attachments(seat,'Rampage').each { |a| battle_trigger(seat,'Rampage',a[:id]) } if @striking[seat]
    Array(@strike_weapons&.dig(seat)).each do |weapon|
      name = weapon[:name]
      battle_trigger(seat,name) if name=='Greatsword of Forlorn Visions' || (!ally && ['Sonic Spear','Sword of a Thousand Truths'].include?(name))
    end
    w = @striking[seat]
    return unless w
    case w[:name]
    when 'The Cruel Hand of Timmy' then @chain << ['ongoing trigger',seat,w[:name],nil] unless ally
    when 'The Shatterer' then battle_trigger(seat,w[:name]) unless ally
    when 'Flame Wrath' then @chain << ['flame wrath',seat,nil,nil]
    when 'Brain Hacker'
      @chain << ['combat discard',seat,1-seat,nil] unless ally
    when 'Iceblade Hacker'
      @chain << ['skip ready',seat,target[:id],nil] if ally
    when 'Destiny'
      @chain << ['strength counter',seat,w[:id],nil]
    when 'Thrash Blade'
      if seat==@active && w[:thrash_turn]!=@turn
        w[:thrash_turn] = @turn
        @chain << ['ready thrash',seat,w[:id],nil]
      end
    end
  end

  def resolve_damage_trigger(op,seat,id)
    p = mine(seat)
    case op
    when 'break stealth'
      a = @attachments.find { |item| item[:id]==id }
      remove_attachment(a) if a
    when 'destroy damaged ally'
      target = find(id)
      owner = @players.find { |pl| pl[:allies].include?(target) }
      if owner
        destroy_ally(target)
      end
    when 'combat discard' then choose_discards(id,1)
    when 'skip ready' then find(id)[:skip_ready] = true if find(id)
    when 'strength counter'
      w = p[:weapons].find { |item| item[:id]==id }
      w[:strength] = w.fetch(:strength,0)+1 if w
    when 'ready thrash'
      p[:hero][:ready] = true
      w = p[:weapons].find { |item| item[:id]==id }
      w[:ready] = true if w
    end
  end
end
