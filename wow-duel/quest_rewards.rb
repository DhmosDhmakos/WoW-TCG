module QuestRewards
  # A pending reward holds cards outside the deck until every choice is made.
  REVEAL_REWARDS = {
    'The Scourge Cauldrons' => [4,%w[quest]],
    'Overseer Oilfist' => [4,%w[weapon armor item]],
    'Eagle Eye' => [4,nil],
    'Big Game Hunter' => [4,%w[weapon armor item]],
    'Kibler’s Exotic Pets' => [3,%w[ally]],
    'Zapped Giants' => [3,%w[instant ability]],
    'It’s a Secret to Everybody' => [3,nil],
    'The Princess Trapped' => [2,nil]
  }.freeze

  def quest_choices(name,card)
    return [] if mine(1-@actor)[:allies].any? { |a| a[:name]=='Greefer' }
    return [] if card['your_turn'] && @active!=@actor
    allies = mine[:allies]
    if card['both_modes_heroes']
      ids = case name
            when 'Manhunt','Thwarting Kolkar Aggression' then %w[P1 P2]
            when 'A New Plague' then allies.empty? ? [] : [nil]
            when 'Hidden Enemies','The Perfect Stout' then spell_targets({'target'=>'ally'},@actor)
            else [nil]
            end
      choices=['draw'] + ids.map { |id| ['reward',id].compact.join('~') }
      choices += ids.map { |id| ['both',id].compact.join('~') } if card['both_modes_heroes'].include?(mine[:hero][:name])
      return choices
    end
    case name
    when 'Lazy Peons'
      ids=resource_ids(@actor)
      return mine[:resources].each_with_index.filter_map { |r,i| ids[i] if r==name && i>=mine[:spent] && mine[:quests].any? { |q| q.equal?(r) } }
    when 'Alas, Andorhal'
      return [nil]+portal_graves.group_by { |row| row[1].object_id }.values.flat_map { |rows| (1..[rows.size,3].min).flat_map { |n| rows.map(&:first).combination(n).map { |keys| keys.join('~') } } }
    when "Raene's Cleansing" then return [] unless mine[:completed_quest_turn]==@turn
    when 'Zalazane','As the Crow Flies' then return %w[P1 P2]
    when 'Felendren the Banished' then return allies.reject { |a| Duel::CARDS[printed_name(a)]['token'] }.map { |a| a[:id] }
    when 'Samophlange' then return equipment(mine).select { |e| e[:ready] }.map { |e| e[:id] }
    when 'Finkle Einhorn, At Your Service!' then return [] unless @actor==@active
    when 'Divino-matic Rod' then return [] unless mine(1-@actor)[:resources].size > mine[:resources].size
    when 'The Defias Brotherhood' then return [] if allies.size < 4
    when 'Dragonkin Menace'
      return @actor == @active ? [] : [nil]
    when 'The Missing Diplomat','Tooga’s Quest' then return [] unless @actor == @active
    when 'Standards and Practices', 'Counterattack!' then return [] unless mine(1-@actor)[:allies].size > allies.size
    when 'Torek’s Assault' then return [] unless mine[:ally_hit_hero]
    when 'Into the Maw of Madness'
      choices = []
      choices << 'ready resource' if funds(@actor)>0
      choices << 'exhausted resource' if mine[:spent]>0
      return choices
    when "Corki's Ransom",'When Smokey Sings, I Get Violent'
      resource_ids(@actor)
      return mine[:resources].each_index.filter_map do |index|
        resource=mine[:resources][index]
        resource.instance_variable_get(:@resource_key) if resource==name && mine[:quests].any? { |quest| quest.equal?(resource) }
      end
    when 'Brother Against Brother'
      return [] if @attachments.count { |a| a[:owner]==@actor } + allies.count { |a| Duel::CARDS.dig(a[:name],'totem') } < 3
    when 'Voidwalkers Gone Wild' then return [] unless mine[:hero_hit_ally_turn]==@turn
    when 'Kodo Roundup' then return allies.select { |ally| ally[:ready] }.map { |ally| ally[:id] }
    when 'Timbermaw Ally'
      return mine[:grave].select { |entry| ability_card?(entry) }.map { |entry| mine[:grave].key(entry) }
                         .combination(3).map { |keys| keys.join('~') }
    when 'Leader of the Bloodscale'
      return [] unless allies.any? { |ally| Duel::CARDS.fetch(printed_name(ally)).fetch('cost') >= 5 }
    when 'The Flawless Flame' then return spell_targets({'target'=>'ally'}, @actor)
    when 'The Love Potion' 
      return allies.select { |a| a[:ready] }.map { |a| a[:id] }.combination(2).map { |pair| pair.join('~') }
    when 'Battle of Darrowshire'
      ids = spell_targets({'target'=>'buried ally'},@actor)
      return ids.combination(3).map { |group| group.join('~') }
    end
    card['quest_target'] ? spell_targets({'target'=>card['quest_target']},@actor) : [nil]
  end

  def pay_quest_extra(name,choice)
    case name
    when 'Lazy Peons'
      index=resource_ids(@actor).index(choice)
      q=mine[:resources].delete_at(index)
      mine[:resources].insert(mine[:spent],q)
      mine[:spent]+=1
      mine[:quests].delete_if { |v| v.equal?(q) }
    when "Corki's Ransom",'When Smokey Sings, I Get Violent'
      index=resource_ids(@actor).index(choice)
      resource=mine[:resources].delete_at(index)
      mine[:quests].delete_if { |q| q.equal?(resource) }
      cost=[0,Duel::CARDS[name]['cost']-mine.fetch(:quest_reduction,0)].max
      mine[:spent]-=1 if index<mine[:spent] || (cost>0 && index<mine[:spent]+cost)
      if name=="Corki's Ransom"
        mine[:hand] << resource
      else
        mine[:grave] << resource
        mine[:allies].count { |a| a[:name]=='Morlug Soulslaver' }.times { battle_trigger(@actor,'Morlug Soulslaver',targets:outland_targets('Morlug Soulslaver',@actor)) }
      end
    when 'Felendren the Banished' then exile_ally(find(choice))
    when 'Samophlange' then equipment(mine).find { |e| e[:id]==choice }[:ready]=false
    when 'The Love Potion' then choice.split('~').each { |id| find(id)[:ready] = false }
    when 'Kodo Roundup' then find(choice)[:ready] = false
    when 'Battle of Darrowshire', 'Timbermaw Ally' then choice.split('~').each { |key| mine[:grave].exile(key) }
    when 'Into the Maw of Madness'
      quest=mine[:quests].find { |q| q==name }
      i=mine[:resources].index { |card| card.equal?(quest) } || mine[:resources].index(name)
      mine[:resources].delete_at(i)
      mine[:spent] -= 1 if choice=='exhausted resource'
      mine[:grave] << name
    end
  end

  def resource_from_deck(seat)
    player = mine(seat)
    card = player[:deck].pop
    return unless card
    player[:resources].unshift(String.new(card))
    player[:spent] += 1
  end

  def begin_reward(seat,name,selection=nil)
    p = mine(seat)
    case name
    when "The Fare of Lar'korwi" then p[:instant_ally_turn]=@turn; return
    when 'Lost!' then resolve(['play',seat,'Ringo',nil]); return
    when 'When Smokey Sings, I Get Violent' then portal_destroy_resources([1-seat],[]); return
    when 'Swift Discipline'
      draw_one(seat)
      resolve(['play',1-seat,'Boar',nil]) unless @result
      return
    when "What's Wrong at Cenarion Thicket?"
      draw_one(seat)
      draw_one(1-seat) unless @result
      return
    when 'Totem of Coo', 'In Case of Emergency . . .', 'The Ultimate Bloodsport'
      draws = case name
              when 'Totem of Coo' then 1 + p[:quests].count(name)
              when 'In Case of Emergency . . .' then p[:quests].size
              else p[:quests].empty? ? 1 : 0
              end
      draws.times { draw_one(seat) unless @result }
      return
    when 'The Flawless Flame'
      find(selection)[:no_protection] = true if spell_targets({'target'=>'ally'}, seat).include?(selection)
      return
    when "One Draenei's Junk . . .", "To Serve Kum'isha"
      cards = p[:deck].pop(3).reverse
      quest_revealed(seat,name,cards)
      @log << "#{name} reveals #{cards.join(', ')}."
      choices = cards.uniq.select do |card|
        data = Duel::CARDS.fetch(card)
        cost = data['type'] == 'quest' ? 0 : data.fetch('cost')
        name == "To Serve Kum'isha" ? cost >= 3 : (1..3).cover?(cost)
      end
      @reward = {name: name, seat: seat, resume: @phase, cards: cards, choices: choices}
      @actor, @phase = seat, :quest_choice
      order_reward_bottom if choices.empty?
      return
    when 'Rescue the Survivors!'  then 2.times { resolve(['play',seat,'Draenei Survivor',nil]) }; return
    when 'Wanted: "Hogger"'
      resolve(['play',1-seat,'Hogger',nil])
      (@hogger_rewards ||= {})[mine(1-seat)[:allies].last[:id]]=seat
      return
    when 'Rite of Vision' then resolve(['play',seat,'Spirit Guide',nil]); return
    when 'Alas, Andorhal'
      selection.to_s.split('~').each do |key|
        row=portal_graves.find { |r| r.first==key }
        row[1].exile(row[1].key(row[2])) if row
      end
      return
    when 'Operation Recombobulation'
      p[:recombobulation]=p.fetch(:recombobulation,0)+1
      return
    when 'Manhunt','A New Plague','Poison Water','Thwarting Kolkar Aggression'
      return portal_modal_reward(seat,name,selection)
    when 'Crown of the Earth','Inoculation','The Perfect Stout',"A Refugee's Quandary",'Hidden Enemies',"Solanian's Belongings"
      return modal_quest_reward(seat,name,selection)
    when 'Zalazane' then return choose_discards(selection=='P1' ? 0 : 1,1)
    when 'As the Crow Flies'
      hand=mine(selection=='P1' ? 0 : 1)[:hand]
      return card_decision(seat,"Hand: "+hand.join(', '),['Done']) {}
    when 'The Relics of Wakening'
      p[:allies].each { |a| a[:ready]=true unless a[:attacked_turn]==@turn }
      return
    when "Tundra MacGrann's Stolen Stash"
      2.times { draw_one(seat) } if mine(1-seat)[:hero].dig(:hero_combat_hit,seat)==@turn
      return
    when 'The Haunted Mills'
      options=p[:grave].uniq.select { |n| Duel::CARDS[n]['type']=='ally' }
      return card_decision(seat,name,options) do |n|
        p[:grave].exile(p[:grave].key(p[:grave].find { |card| card==n }))
        p[:mills]=p.fetch(:mills,0)+1
        p[:mills].times { draw_one(seat) }
      end
    when 'The Dying Balance'
      cards=p[:deck].pop(2).reverse
      quest_revealed(seat,name,cards)
      @log << "#{name} reveals #{cards.join(', ')}."
      types=cards.map { |n| ability_card?(n) ? 'ability' : Duel::CARDS[n]['type'] }
      choices=types.uniq.size==2 ? cards.uniq : []
      @reward={name:name,seat:seat,resume:@phase,cards:cards,choices:choices}
      @phase,@actor=:quest_choice,seat
      order_reward_bottom if choices.empty?
      return
    when 'Divino-matic Rod' then return resource_from_deck(seat)
    when 'Finkle Einhorn, At Your Service!'
      options = p[:grave].select { |n| Duel::CARDS[n]['type']=='ally' && Duel::CARDS[n]['cost']<=2 }
      card_decision(seat,name,options.uniq) { |choice| resolve(['play',seat,p[:grave].delete_at(p[:grave].index(choice)),nil]) }
      return
    when 'The Green Hills of Stranglethorn','Belt of the Archmage'
      revealed = p[:deck].pop(3).reverse
      quest_revealed(seat,name,revealed)
      @log << "#{name} reveals #{revealed.join(', ')}."
      take,rest = revealed.partition { |n| name=='Belt of the Archmage' ? ability_card?(n) : n==name }
      p[:hand].concat(take)
      @reward = {name:name,seat:seat,resume:@phase,cards:rest,choices:[]}
      order_reward_bottom
      return
    when 'Are We There, Yeti?'
      3.times { resolve(['play',seat,'Mechanical Yeti',nil]) }
      return
    when 'Tooga’s Quest'
      resolve(['play',seat,'Tooga',nil])
      return
    when 'For the Horde!'
      p[:horde_attack] = p.fetch(:horde_attack,0)+1
      return
    when 'Dragonkin Menace'
      choices = field(seat).map { |c| c[:id] }
    when 'The Missing Diplomat'
      choices = p[:deck].uniq.select { |c| Duel::CARDS[c]['type']=='ally' } + ['finish search']
    else
      count,types = REVEAL_REWARDS[name]
      return unless count
      cards = p[:deck].pop(count).reverse
      return if cards.empty?
      quest_revealed(seat,name,cards)
      @log << "#{name} reveals #{cards.join(', ')}." unless ['It’s a Secret to Everybody','Eagle Eye'].include?(name)
      choices = cards.uniq.select { |c| !types || types.include?(Duel::CARDS[c]['type']) || (types.include?('ability') && ability_card?(c)) }
    end
    @reward = {name:name, seat:seat, resume:@phase, cards:cards, choices:choices}
    @actor = name=='The Princess Trapped' ? 1-seat : seat
    @phase = :quest_choice
    order_reward_bottom if choices.empty?
  end

  def modal_quest_reward(seat,name,selection)
    mode,id=selection.split('~')
    return draw_one(seat) if mode=='draw'
    p=mine(seat)
    extra=mode=='both' ? 1 : 0
    case name
    when 'Crown of the Earth'
      cards=p[:hand].shift(p[:hand].size)
      order_hand_bottom(seat,cards,cards.size+extra)
    when 'Hidden Enemies','The Perfect Stout'
      return unless spell_targets({'target'=>'ally'},seat).include?(id)
      a=find(id)
      if name=='Hidden Enemies'
        a[:temporary_keys]=Array(a[:temporary_keys]) | ['Ferocity']
        a[:keys] |= ['Ferocity']
      else
        a[:frozen]=true
      end
      draw_one(seat) if extra==1
    else
      options=case name
              when 'Inoculation' then p[:allies].map { |a| a[:id] }
              when "A Refugee's Quandary" then equipment(p).map { |e| e[:id] }
              else p[:grave].uniq.select { |n| ability_card?(n) }
              end
      return draw_one(seat) if options.empty? && extra==1
      card_decision(seat,name,options) do |key|
        if name=='Inoculation'
          ally=find(key)
          p[:allies].delete(ally)
          mine(ally.fetch(:owner,seat))[:hand] << printed_name(ally)
        elsif name=="A Refugee's Quandary"
          equipment(p).find { |e| e[:id]==key }[:ready]=true
        else
          p[:deck] << p[:grave].delete_at(p[:grave].index(key))
        end
        draw_one(seat) if extra==1
      end
    end
  end

  def choose_reward(choice)
    r = @reward
    p = mine(r[:seat])
    case r[:name]
    when 'Dragonkin Menace' then find(choice)[:ready] = true
    when 'The Missing Diplomat'
      unless choice=='finish search'
        p[:hand] << p[:deck].delete_at(p[:deck].index(choice))
        quest_revealed(r[:seat],r[:name],[choice])
        @log << "#{r[:name]} reveals #{choice}."
      end
      p[:deck].shuffle!(random:@rng)
    else
      cards = r[:cards]
      cards.delete_at(cards.index(choice))
      if @phase == :quest_bottom
        p[:deck].unshift(choice)
      elsif r[:name]=='It’s a Secret to Everybody'
        p[:deck] << choice
      else
        p[:hand] << choice
      end
      return order_reward_bottom
    end
    finish_reward
  end

  def order_reward_bottom
    r = @reward
    if r[:cards].uniq.size <= 1
      mine(r[:seat])[:deck].unshift(*r[:cards])
      finish_reward
    else
      @actor,@phase = r[:seat],:quest_bottom
      r[:choices] = r[:cards].uniq
    end
  end

  def finish_reward
    resume = @reward[:resume]
    @reward = nil
    window(resume)
  end
end
