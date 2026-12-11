module TalentsAndTotems
  TALENT_EFFECTS=['cold snap','cold blood','eviscerate','expose armor','premeditation','totemic call','dark pact','mocking blow','mortal strike','shield bash'].freeze

  def ability_card?(name)
    card=Duel::CARDS.fetch(name)
    %w[instant ability].include?(card['type']) || !!card['totem']
  end

  def destroy_ability(id)
    attachment=@attachments.find { |a| a[:id]==id }
    attachment ? remove_attachment(attachment) : destroy_ally(find(id)) if attachment || find(id)
  end

  def equipment_targetable?(item,seat)
    return false if item[:name]=='Sky-Hunter Swift Boots'
    opponent=mine(1-seat)
    !opponent[:weapons].include?(item) || opponent[:armor].none? { |a| a[:name]=='Stronghold Gauntlets' }
  end

  def ready_shields(seat)
    mine(seat)[:armor].select { |a| a[:ready] && Duel::CARDS[a[:name]]['slot']=='Off-Hand' }
  end

  def talent_targets(card,seat)
    p=mine(seat)
    budget=funds(seat)+p.fetch(:card_discount,0)
    case card['target']
    when 'own pet' then p[:allies].select { |a| Duel::CARDS[printed_name(a)]['pet'] && a[:indestructible]!=@turn }.map { |a| a[:id] }
    when 'pay X' then (0..budget-card['cost']).map(&:to_s)
    when 'finisher damage','finisher armor'
      count=[5,p[:grave].count { |c| grave_combo?(seat,c) }].min
      if card['target']=='finisher damage'
        characters.flat_map { |c| (0..count).map { |n| "#{c[:id]}~#{n}" } }
      else
        ids=@players.flat_map { |pl| pl[:armor].map { |a| a[:id] } }
        ['no targets']+(1..[count,ids.size].min).flat_map { |n| ids.combination(n).map { |group| group.join('~') } }
      end
    when 'bash cost'
      costs=ready_shields(seat).map { |s| s[:id] }
      costs.unshift('pay resources') if budget>=card['cost']
      characters.flat_map { |c| costs.map { |cost| "#{c[:id]}~#{cost}" } }
    when 'totem modes'
      elements=%w[Air Earth Fire Water]
      (1..4).flat_map do |n|
        elements.combination(n).flat_map do |combo|
          modes=combo.join(' + ')
          combo.include?('Fire') ? characters.map { |c| "#{modes}~#{c[:id]}" } : [modes]
        end
      end
    end
  end

  def pay_talent_cost(seat,name,id,cost)
    case name
    when 'Dark Pact'
      pet=find(id)
      id=Duel::CARDS[pet[:name]]['cost'].to_s
      destroy_ally(pet)
    when 'Cold Snap' then cost+=id.to_i
    when 'Envenom','Eviscerate' then select_grave_cost(seat,id.split('~').last.to_i,'combo')
    when 'Expose Armor' then select_grave_cost(seat,id.split('~').size,'combo') unless id=='no targets'
    when 'Shield Bash'
      id,method=id.split('~')
      if method!='pay resources'
        ready_shields(seat).find { |a| a[:id]==method }[:ready]=false
        cost=0
      end
    end
    [id,cost]
  end

  def select_grave_cost(seat,count,type)
    return if count.zero?
    grave=mine(seat)[:grave]
    keys=grave.filter_map do |c|
      card=Duel::CARDS[c]
      grave.key(c) if type=='combo' ? grave_combo?(seat,c) : card['type']=='ally'
    end
    if keys.size==count
      keys.each { |k| grave.exile(k) }
    else
      card_decision(seat,"Remove a #{type} from your graveyard (#{count} left)",keys) do |key|
        grave.exile(key)
        select_grave_cost(seat,count-1,type)
      end
    end
  end

  def talent_power_moves
    moves=[]
    p=mine
    if p[:grave].count { |c| Duel::CARDS[c]['type']=='ally' }>=3
      p[:allies].select { |a| a[:name]=='Augustus Corpsemonger' && a[:ready] && can_activate_now?(a) }.each do |a|
        @players.each { |pl| pl[:allies].each { |target| moves << "consume allies|#{a[:id]}|#{target[:id]}" } }
      end
    end
    @attachments.select { |a| a[:name]=='Soul Link' && a[:owner]==@actor }.each do |a|
      p[:allies].each { |ally| moves << "link soul|#{a[:id]}|#{ally[:id]}" }
    end
    moves
  end

  def talent_events(step,seat)
    events=[]
    if step==:ready
      mine(seat)[:allies].each do |ally|
        case ally[:name]
        when 'Healing Stream Totem' then events << {id:ally[:id],link:['ongoing trigger',seat,ally[:name],nil]}
        when 'Searing Totem' then events << {id:ally[:id],link:['battle trigger',seat,ally[:name],nil]}
        end
      end
    end
    @attachments.each do |a|
      next unless a[:owner]==seat
      if (step==:end && a[:name]=='Spirit Healer') || (step==:ready && seat==@active && a[:name]=='Last Stand')
        events << {id:a[:id],link:['ongoing trigger',seat,a[:name],a[:id]]}
      end
    end
    events
  end

  def choose_totem_targets
    link=@chain.find { |op,_,name,id| op=='battle trigger' && name=='Searing Totem' && !id }
    return unless link
    card_decision(link[1],'Searing Totem · Choose a target',characters.map { |c| c[:id] }) do |key|
      link[3]=key
      choose_totem_targets
    end
  end

  def resolve_talent_spell(seat,name,id)
    p=mine(seat)
    target=find(id)
    case name
    when 'Cold Blood'
      draw_one(seat)
      p[:cold_blood]=@turn
    when 'Mocking Blow','Mortal Strike'
      return unless target
      if name=='Mocking Blow'
        target[:mocked_by],target[:mocked_turn]=p[:hero][:id],@turn
        amount=1
      else
        target[:unhealable_turn]=@turn
        weapon=melee_weapon(p)
        amount=1+(weapon ? weapon_attack(p,weapon) : 0)
      end
      hero_damage(seat,[[target,amount]])
    when 'Dark Pact' then id.to_i.times { draw_one(seat) }
    when 'Eviscerate'
      key,x=id.split('~')
      hero_damage(seat,[[find(key),2+x.to_i]]) if find(key)
    when 'Expose Armor' then id.split('~').each { |key| destroy_equipment(key) } unless id=='no targets'
    when 'Cold Snap' then choose_frost_cards(seat,id.to_i,[])
    when 'Premeditation' then search_combos(seat,2)
    when 'Totemic Call'
      modes,key=id.split('~')
      return if key && !find(key)
      active=modes.split(' + ') & p[:allies].filter_map { |a| Duel::CARDS[a[:name]]['totem'] }
      if active.include?('Air')
        p[:hero][:ready]=true
        weapon=melee_weapon(p)
        weapon[:ready]=true if weapon
      end
      if active.include?('Earth')
        p[:allies].each { |a| a[:atk]+=1; a[:turn_bonus]=a.fetch(:turn_bonus,0)+1 }
      end
      water=-> { 2.times { draw_one(seat) } if active.include?('Water') }
      active.include?('Fire') ? hero_damage(seat,[[find(key),2]]) { water.call } : water.call
    when 'Shield Bash'
      return unless target
      hero_damage(seat,[[target,1]]) do
        owner=@players.index { |pl| pl[:hero].equal?(target) }
        if owner
          links=@chain.select { |op,i,c| op=='play' && i==owner && ability_card?(c) }
          card_decision(seat,name,links.map(&:last),optional:true) do |key|
            link=links.find { |l| l.last==key }
            @chain.delete(link)
            mine(owner)[:grave] << link[2]
          end
        end
      end
    end
  end

  def search_combos(seat,remaining)
    p=mine(seat)
    choices=p[:deck].uniq.select { |c| Duel::CARDS[c]['combo'] }
    if choices.empty? || remaining.zero?
      p[:deck].shuffle!(random:@rng)
      return
    end
    card_decision(seat,'Premeditation · Choose a Combo',choices+['Finish search']) do |name|
      if name=='Finish search'
        p[:deck].shuffle!(random:@rng)
      else
        p[:hand] << p[:deck].delete_at(p[:deck].index(name))
        @log << "P#{seat+1} reveals #{name}."
        search_combos(seat,remaining-1)
      end
    end
  end

  def choose_frost_cards(seat,remaining,taken)
    return if remaining.zero?
    grave=mine(seat)[:grave]
    options=grave.uniq.select { |c| Duel::CARDS[c]['ability_tag']=='Frost' && !taken.include?(c) }
    card_decision(seat,'Cold Snap · Recover a different Frost ability',options,optional:true) do |name|
      mine(seat)[:hand] << grave.take(grave.key(grave.find { |c| c==name }))
      choose_frost_cards(seat,remaining-1,taken+[name])
    end
  end

  def last_stand_upkeep(seat,key)
    a=@attachments.find { |ability| ability[:id]==key }
    return unless a
    p=mine(seat)
    options=['Destroy Last Stand']
    options.unshift('Discard two cards') if p[:hand].size>=2
    card_decision(seat,'Last Stand',options) do |choice|
      choice=='Destroy Last Stand' ? remove_attachment(a) : choose_discards(seat,2)
    end
  end

  def revive_wounded(seat)
    grave=mine(seat)[:grave]
    card_decision(seat,'Spirit Healer',spell_targets({'target'=>'buried ally'},seat),optional:true) do |key|
      resolve(['play',seat,grave.take(key),nil])
      refresh_army(mine(seat))
      ally=mine(seat)[:allies].last
      ally[:damage]=ally[:hp]-1
    end
  end

  def move_attachment(seat,key)
    a=@attachments.find { |ability| ability[:id]==key }
    return unless a && find(a[:host])
    card=Duel::CARDS[a[:name]]
    options=case card['target']
            when 'hero' then @players.map { |pl| pl[:hero] }
            when 'opposing character' then field(1-a[:owner])
            when 'friendly character' then field(a[:owner])
            when 'ally','exhausted ally' then @players.flat_map { |pl| pl[:allies] }
            when 'none' then [mine(a[:owner])[:hero]]
            else characters
            end
    ids=options.map { |c| c[:id] }-[a[:host]]
    card_decision(seat,'Inventor’s Focal Sword · Choose the new host',ids) do |id|
      a[:host]=id
      control_ally(find(id),a[:owner],:attachment,a[:id]) if a[:name]=='Mind Control'
    end
  end
end
