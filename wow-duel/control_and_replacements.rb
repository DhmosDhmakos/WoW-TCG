module ControlAndReplacements
  def printed_name(ally) = ally[:borrow_original] || ally[:printed_name] || ally[:name]

  def resource_ids(seat)
    p=mine(seat)
    p[:resources].each_with_index.map do |card,index|
      unless card.instance_variable_defined?(:@resource_key)
        copy=String.new(card)
        @resource_serial=(@resource_serial || 0)+1
        copy.instance_variable_set(:@resource_key,"R#{seat+1}-#{@resource_serial}")
        q=p[:quests].index { |name| name.equal?(card) }
        p[:quests][q]=copy if q
        p[:resources][index]=copy
        card=copy
      end
      card.instance_variable_get(:@resource_key)
    end
  end

  def public_resource_labels(viewer)
    result={}
    @players.each_with_index do |p,seat|
      resource_ids(seat).each_with_index do |key,i|
        card=p[:resources][i]
        visible=viewer==seat || p[:quests].any? { |q| q.equal?(card) }
        result[key]="P#{seat+1} · #{visible ? card : 'Face-down resource'} · #{i<p[:spent] ? 'exhausted' : 'ready'} · #{key}"
      end
    end
    result
  end

  def destroy_resource(key)
    @players.each_with_index do |p,seat|
      i=resource_ids(seat).index(key)
      next unless i
      card=p[:resources].delete_at(i)
      p[:quests].delete_if { |q| q.equal?(card) }
      p[:spent]-=1 if i<p[:spent]
      p[:allies].count { |a| a[:name]=='Morlug Soulslaver' }.times { battle_trigger(@players.index(p),'Morlug Soulslaver',targets:outland_targets('Morlug Soulslaver',@players.index(p))) }
      p[:grave] << String.new(card)
      return
    end
  end

  def final_power_moves
    moves=[]
    p=mine
    p[:allies].each do |a|
      if a[:name]=='Helwen' && a[:ready] && can_activate_now?(a)
        @players.each { |pl| pl[:allies].each { |target| moves << "charm|#{a[:id]}|#{target[:id]}" } }
      elsif a[:name]=='Kaal Soulreaper' && funds(@actor)>=7
        moves << "unleash souls|#{a[:id]}"
      end
    end
    equipment(p).each do |item|
      case item[:name]
      when 'Invulnerable Mail','Twig of the World Tree'
        n=item[:name]=='Invulnerable Mail' ? 2 : 1
        resource_ids(@actor).combination(n) { |keys| moves << "consume resources|#{item[:id]}|#{keys.join('~')}" }
      when 'Hearthstone'
        moves << "keep equipment|#{item[:id]}" if item[:ready] && funds(@actor)>=6
      end
    end
    moves
  end

  def resolve(link)
    previous=@resolving_card
    op,seat,source,detail=link
    name=case op
         when 'invoke','use equipment' then source.split('~').first
         when 'Ta’zo flip' then 'Ta’zo'
         when 'flame wrath' then 'Flame Wrath'
         when 'sacred duty heal' then 'Sacred Duty'
         else source
         end
    data=Duel::CARDS[name] || {}
    school=data['damage_school'] || ({'Rotun Daggerhand'=>'melee',"Yanna Dai'shalan"=>'nature','Ozzati'=>'fire','Harrigan Soulsunder'=>'shadow','Morova of the Sands'=>'nature','Daspien Bladedancer'=>'melee','Ta’zo'=>'fire','Infernal fire'=>'fire','Dizdemona'=>'shadow','Radak Doombringer'=>'shadow','Omedus the Punisher'=>'shadow','Shadow Bolt'=>'shadow','Rain of Fire'=>'fire','Corruption'=>'shadow','Eye of Flame'=>'fire'})[name]
    @resolving_card={link:link[4],name:name,seat:seat,school:school,ability:data['type'] && ability_card?(name),source:(op=='invoke' ? source.split('~').last : link[5]),op:op}
    # Targets chosen before a response can become illegal before resolution.
    target_arg=(op=='Ta’zo flip' ? source : detail)
    target_arg=portal_target_argument(op,name,target_arg)
    if protected_target?(seat,target_arg) && targeted_operation?(op) && data['effect']!='divide'
      if op=='play' && %w[two\ optional\ characters life\ arc\ pair chain\ targets cleave\ targets two\ characters two\ ally\ clauses].include?(data['target'])

        link=link.dup
        link[3]=detail.split(':').map { |id| protected_target?(seat,id) ? 'illegal' : id }.join(':')
      else
        mine(seat)[:grave] << source if op=='play'
        return
      end
    end
    super(link)
  ensure
    @resolving_card=previous
  end

  def card_decision(seat,prompt,options,optional:false,&apply)
    origin=@resolving_card
    super(seat,prompt,options,optional:optional) do |value|
      previous=@resolving_card
      begin
        @resolving_card=origin
        apply.call(value)
      ensure
        @resolving_card=previous
      end
    end
  end

  def targeted_operation?(op)
    ['play','use ally','use equipment','hero power','Ta’zo flip','charm','smash','consume allies','invoke','ally trigger','battle trigger','target entry','Abbie trigger'].include?(op)
  end

  def protected_target?(seat,value)
    hero=mine(1-seat)[:hero]
    return false unless value.is_a?(String)
    return true if @attachments.any? { |a| a[:name]=='Flight Form' && value.split(/[|:~]/).include?(mine(a[:owner])[:hero][:id]) }
    return true if @attachments.any? { |a| (a[:name]=='Blessing of Freedom' && value.split(/[|:~]/).include?(a[:host])) || (a[:name]=='Shadowmeld' && value.split(/[|:~]/).include?(mine(a[:owner])[:hero][:id])) }
    return true if value.split(/[|:~]/).any? { |key| key.start_with?('E') && portal_permanent(key)&.dig(:name)=='Sky-Hunter Swift Boots' }
    parts=value.split(/[|:~]/)
    (hero[:untargetable]==@turn && parts.include?(hero[:id])) || parts.any? { |key| key.start_with?('A','H') && find(key)&.dig(:keys)&.include?('Untargetable') }
  end

  def legal
    moves=super

    moves.reject do |move|
      op,x,y=move.split('|')
      name=op=='invoke' ? portal_permanent(x)&.dig(:name) : x
      arg=['target entry','Ta’zo flip'].include?(op) ? x : y
      targeted_operation?(op) && protected_target?(@actor,portal_target_argument(op,name,arg))
    end
  end

  def spell_targets(card,seat)
    targets=super
    return targets unless targets
    targets.reject { |id| protected_target?(seat,id) }
  end

  def battle_trigger(seat,name,detail=nil,targets:nil)
    targets=targets.reject { |id| protected_target?(seat,id) } if targets
    super(seat,name,detail,targets:targets)
  end

  def modified_packet(attacker,target,amount,victim,bypass)
    context=@resolving_card || {}
    source=attacker || find(context[:source])
    hero_seat=@players.index { |p| p[:hero].equal?(source) }
    if hero_seat
      school=@combat_damage ? nil : context[:school]
      @damage_school=school
      p=mine(hero_seat)
      amount+=p[:armor].count { |a| a[:name]=='Chromatic Cloak' } if !@combat_damage && context[:ability]
      amount += 2*@attachments.count { |a| a[:owner]==hero_seat && a[:name]=='Fel Armor' } if !@combat_damage && context[:ability] && amount.positive?
      amount+=p.fetch(:arcane_links,{}).fetch(context[:link],0) if context[:ability] && amount.positive?
      amount+=portal_attachments(hero_seat,'Moonkin Form').size if Duel::CARDS.dig(context[:name],'ability_tag').to_s.start_with?('Balance') && amount.positive?
      if school=='nature' && p[:stormstrike]==@turn && amount>0
        amount+=2
        p.delete(:stormstrike)
      end
      if school=='fire'
        amount*=2**@attachments.count { |a| a[:owner]==hero_seat && a[:name]=='World in Flames' }
      elsif school=='shadow'
        amount+=@attachments.count { |a| a[:owner]==hero_seat && a[:name]=='Shadowform' }
      end
    end
    if hero_seat && !@combat_damage && context[:ability] && amount.positive?
      amount += p[:armor].count { |a| a[:name]=='Gauntlets of Vindication' }
      amount += p[:allies].count { |a| a[:name]=='Tomadae the Magnificent' }
    end
    amount=stance_damage(attacker,target,amount,bypass)
    return amount if bypass
    amount = [0,amount-1].max if (@combat_damage || @spell_combat) && target[:name]=='Shelly'
    amount = [0,amount-portal_attachments(victim,'Pain Suppression').size].max if target.equal?(mine(victim)[:hero])
    if amount.positive? && target[:divine_shield] && target[:name]=='Miandra'
      target.delete(:divine_shield)
      return 0
    end
    if @combat_damage && attacker && target==mine(victim)[:hero] && !hero_seat
      saved=[amount,mine(victim).fetch(:mana_shield,0)].min
      mine(victim)[:mana_shield]=mine(victim).fetch(:mana_shield,0)-saved
      amount-=saved
    end
    if amount.positive?
      ward=@attachments.find { |a| (a[:name]=='Power Word: Shield' && a[:host]==target[:id]) || (a[:name]=='Inner Fire' && a[:owner]==victim && target==mine(victim)[:hero]) }
      if ward
        battle_trigger(ward[:owner],'consume ward',ward[:id])
        return 0
      end
    end
    return 0 if target.equal?(mine(victim)[:hero]) && @attachments.any? { |a| a[:owner]==victim && a[:name]=='Ice Block' }
    return 0 if @combat_damage && target[:name]=='Brother Rhone' && attacker && @combat.first==attacker[:id] && !hero_seat
    if !(@combat_damage || @spell_combat) && context[:ability]
      amount = [0,amount-@attachments.count { |a| a[:host]==target[:id] && a[:name]=='Dampen Magic' }].max
    end
    if @combat_damage || @spell_combat
      return 0 if attacker&.dig(:no_combat_out)==@turn || target[:no_combat_in]==@turn
      return 0 if target[:id]==@protecting_id && target.equal?(mine(victim)[:hero]) && @attachments.any? { |a| a[:owner]==victim && a[:name]=='Undaunted Defense' }
    end
    return 0 if @attachments.any? { |a| a[:name]=='Blessing of Protection' && [source&.dig(:id),target[:id]].include?(a[:host]) }
    source_id=source&.dig(:id) || context[:source]
    if source_id && target.equal?(mine(victim)[:hero])
      Array(mine(victim)[:holy_shields]).each do |shield|
        next unless shield[:turn]==@turn && shield[:source]==source_id
        saved=[shield[:remaining],amount].min
        shield[:remaining]-=saved
        amount-=saved
        battle_trigger(victim,'holy reflection',[source_id,saved]) if saved>0
      end
    end
    amount
  end

  def heal(target,amount)
    context=@resolving_card
    if context && !['use ally','ally trigger'].include?(context[:op]) && context[:name] &&
       (Duel::CARDS.dig(context[:name],'hero_heal') || ['Thatia Truthbringer','Boris Brightbeard','Grennan Stormspeaker','Seal of Light','Spiritual Healing','Sacred Duty'].include?(context[:name]))
      amount+=mine(context[:seat])[:armor].count { |a| a[:name]=='Hide of the Wild' } if amount>0
    end
    if amount.positive? && (owner=@players.index { |pl| pl[:hero].equal?(target) })
      amount += 2*@attachments.count { |a| a[:owner]==owner && a[:name]=='Fel Armor' }
    end
    amount += 2*@attachments.count { |a| a[:host]==target[:id] && a[:name]=='Amplify Magic' } if amount.positive?
    owner=@players.index { |pl| pl[:hero]==target || pl[:allies].include?(target) }
    amount+=portal_attachments(owner,'Tree of Life').size if owner && amount>0
    before=target[:damage]
    super(target,amount)
    if target[:damage]<before && context
      seat=context[:seat]
      if Duel::CARDS.dig(context[:name],'hero_heal') || %w[Thatia].include?(context[:name]) || ['Thatia Truthbringer','Boris Brightbeard','Grennan Stormspeaker','Seal of Light','Spiritual Healing','Sacred Duty'].include?(context[:name])
        mine(seat)[:hero_healed_turn]=@turn
      end
      if context[:ability] && context[:op]!='use ally'
        mine(seat)[:weapons].count { |w| w[:name]=='Benediction' }.times { battle_trigger(seat,'Naolin draw') }
      end
      if context[:ability] && field(seat).include?(target) && context[:op]!='use ally'
        portal_attachments(seat,'Illumination').each { battle_trigger(seat,'Inner Focus',Duel::CARDS[context[:name]]['cost']) }
      end
      victim=@players.index { |pl| pl[:hero]==target }
      if victim && (context[:op]=='use ally' || context[:op]=='ally trigger' || seat!=victim)
        portal_attachments(victim,'Spiritual Attunement').each { battle_trigger(victim,'Spiritual Attunement') }
      end
    end
  end

  def control_ally(ally,seat,kind,source=nil)
    return unless ally
    (@control_serial ||= 0)
    @control_serial+=1
    (ally[:controls] ||= []) << {kind:kind,source:source,seat:seat,order:@control_serial}
    synchronize_controls
  end

  def synchronize_controls
    @players.flat_map { |pl| pl[:allies] }.each do |ally|
      effects=ally[:controls]
      if effects
        effects.reject! do |e|
          (e[:kind]==:turn && e[:source]!=@turn) ||
          (e[:kind]==:attachment && !@attachments.any? { |a| a[:id]==e[:source] && a[:host]==ally[:id] }) ||
            (e[:kind]==:charm && find(e[:source])&.dig(:ready)!=false)
        end
        owner=effects.last&.dig(:seat) || ally[:owner]
        current=@players.index { |p| p[:allies].include?(ally) }
        if owner && current!=owner
          end_combat if @combat&.include?(ally[:id])
          mine(current)[:allies].delete(ally)
          mine(owner)[:allies] << ally
          ally[:born]=@turn
          ally[:can_activate]=false
        end
      end
      sheep=@attachments.any? { |a| (a[:name]=='Polymorph' && a[:host]==ally[:id]) || (a[:name]=='Megamorph' && a[:hosts].include?(ally[:id])) }
      if sheep && !ally[:printed_name]
        ally[:printed_name]=ally[:name]
        ally[:name]='Sheep'
        ally[:atk]-=ally.delete(:continuous_attack) || 0
        ally[:hp]-=ally.delete(:continuous_health) || 0
      elsif !sheep && ally[:printed_name]
        ally[:name]=ally.delete(:printed_name)
      end
    end
  end

  def choose_helwen_ready
    key=@helwen_ready.shift
    return collect_triggers(:ready) unless key
    card_decision(@active,'Helwen',['Ready','Stay exhausted']) do |choice|
      find(key)[:ready]=true if choice=='Ready' && find(key)
      synchronize_controls
      choose_helwen_ready
    end
  end

  def control_events(step,seat)
    events=[]
    if step==:end
      @attachments.select { |a| a[:owner]==seat && a[:name]=='Blessing of Protection' }.each do |a|
        events << {id:a[:id],link:['battle trigger',seat,'expire attachment',a[:id]]}
      end
    end
    if seat==@active && [:ready,:end].include?(step)
      mine(seat)[:allies].select { |a| a[:name]=='Infernal' }.each do |a|
        events << {id:a[:id],link:['ongoing trigger',seat,step==:ready ? 'Infernal upkeep' : 'Infernal fire',a[:id]]}
      end
    end
    events
  end

  def infernal_upkeep(seat,key)
    p=mine(seat)
    card_decision(seat,'Infernal · Discard or give control',['Give control']+p[:hand].uniq) do |choice|
      if choice=='Give control'
        control_ally(find(key),1-seat,:permanent)
      else
        p[:grave] << p[:hand].delete_at(p[:hand].index(choice))
      end
    end
  end

  def secret_number(seat,key)
    enter_number(seat,0) do |first|
      enter_number(1-seat,0) do |second|
        @log << "Barak the Shamed: P#{seat+1} chose #{first}, P#{2-seat} chose #{second}."
        settle=->(winner) do
          control_ally(find(key),winner,:permanent)
          mine(winner)[:hero][:damage]+= winner==seat ? first : second
        end
        if first==second
          card_decision(seat,'Barak · Choose the winner of the tie',%w[P1 P2]) { |v| settle.call(v=='P1' ? 0 : 1) }
        else
          settle.call(first>second ? seat : 1-seat)
        end
      end
    end
  end

  def enter_number(seat,number,&done)
    card_decision(seat,"Barak · Your secret number is #{number}",['Confirm']+('0'..'9').to_a+['Clear']) do |digit|
      if digit=='Confirm'
        done.call(number)
      else
        enter_number(seat,digit=='Clear' ? 0 : number*10+digit.to_i,&done)
      end
    end
  end

  def resurrect_all
    @revivals=@players.each_with_index.flat_map do |p,i|
      p[:grave].dup.filter_map { |c| [i,p[:grave].take(p[:grave].key(c))] if Duel::CARDS[c]['type']=='ally' }
    end
    continue_revivals
  end

  def continue_revivals
    while @revivals&.any? && %i[action attack defend end draw ready].include?(@phase)
      controller,name,owner=@revivals.shift
      resolve(['play',controller,name,nil])
      mine(controller)[:allies].last[:owner]=owner if owner
    end
  end

  def flush_pending_draws
    return if @result
    unless @pending_draws&.any?
      if @deferred_discard
        args,@deferred_discard=@deferred_discard,nil
        choose_discards(*args)
      end
      return
    end
    seat=@pending_draws.shift
    pools=@attachments.select { |a| a[:owner]==seat && a[:name]=='Forbidden Knowledge' }
    options=pools.flat_map do |a|
      cards=@forbidden_pools[a[:id]]
      cards.uniq.map { |n| ["#{a[:id]} · #{n}",[cards,n]] }
    end.to_h
    if options.empty?
      flush_pending_draws
      return
    end
    previous=@card_choice
    card_decision(seat,'Forbidden Knowledge · Choose a card',options.keys) do |choice|
      cards,name=options.fetch(choice)
      mine(seat)[:hand] << cards.delete_at(cards.index(name))
      @card_choice=previous
    end
  end

  def roll_elixir(seat)
    card_decision(seat,'Noggenfogger Elixir',mine(seat)[:allies].map { |a| a[:id] }) do |id|
      face=@rng.rand(1..6)
      @log << "Noggenfogger Elixir rolled #{face}."
      case face
      when 1,2 then find(id)[:indestructible]=@turn
      when 3,4 then find(id)[:ready]=true
      else find(id)[:unattackable]=@turn
      end
    end
  end

  attr_reader :carry_equipment
  def start_concession(seat)
    @carry_equipment=[[],[]]
    select_carry(seat,seat) { select_carry(1-seat,seat) { @result="Player #{2-seat} wins by concession." } }
  end

  def select_carry(owner,conceding,&done)
    items=equipment(mine(owner))-@carry_equipment[owner]
    return done.call if items.empty?
    card_decision(owner,'Hearthstone · Keep equipment for the next game',items.map { |e| e[:id] }+['Finish']) do |id|
      if id=='Finish'
        done.call
      else
        @carry_equipment[owner] << items.find { |e| e[:id]==id }
        select_carry(owner,conceding,&done)
      end
    end
  end

  def restore_equipment(groups)
    groups.each_with_index do |items,seat|
      items.each do |original|
        name=original[:name]
        p=mine(seat)
        i=p[:deck].index(name)
        p[:deck].delete_at(i) if i
        zone={'item'=>:items,'weapon'=>:weapons,'armor'=>:armor}.fetch(Duel::CARDS[name]['type'])
        @serial+=1
        p[zone] << original.merge(id:"E#{@serial}")
      end
    end
  end
end
