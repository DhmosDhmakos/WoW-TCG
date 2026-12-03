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
    allies = mine[:allies]
    case name
    when "Raene's Cleansing" then return [] unless mine[:completed_quest_turn]==@turn
    when 'Samophlange' then return equipment(mine).select { |e| e[:ready] }.map { |e| e[:id] }
    when 'Finkle Einhorn, At Your Service!' then return [] unless @actor==@active
    when 'Divino-matic Rod' then return [] unless mine(1-@actor)[:resources].size > mine[:resources].size
    when 'The Defias Brotherhood' then return [] if allies.size < 4
    when 'Dragonkin Menace'
      return @actor == @active ? [] : [nil]
    when 'The Missing Diplomat','Tooga’s Quest' then return [] unless @actor == @active
    when 'Counterattack!' then return [] unless mine(1-@actor)[:allies].size > allies.size
    when 'Torek’s Assault' then return [] unless mine[:ally_hit_hero]
    when 'Into the Maw of Madness'
      choices = []
      choices << 'ready resource' if funds(@actor)>0
      choices << 'exhausted resource' if mine[:spent]>0
      return choices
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
    when 'Samophlange' then equipment(mine).find { |e| e[:id]==choice }[:ready]=false
    when 'The Love Potion' then choice.split('~').each { |id| find(id)[:ready] = false }
    when 'Battle of Darrowshire' then choice.split('~').each { |key| mine[:grave].take(key) }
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

  def begin_reward(seat,name)
    p = mine(seat)
    case name
    when 'Divino-matic Rod' then return resource_from_deck(seat)
    when 'Finkle Einhorn, At Your Service!'
      options = p[:grave].select { |n| Duel::CARDS[n]['type']=='ally' && Duel::CARDS[n]['cost']<=2 }
      card_decision(seat,name,options.uniq) { |choice| resolve(['play',seat,p[:grave].delete_at(p[:grave].index(choice)),nil]) }
      return
    when 'The Green Hills of Stranglethorn','Belt of the Archmage'
      revealed = p[:deck].pop(3).reverse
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
      @log << "#{name} reveals #{cards.join(', ')}." unless ['It’s a Secret to Everybody','Eagle Eye'].include?(name)
      choices = cards.uniq.select { |c| !types || types.include?(Duel::CARDS[c]['type']) || (types.include?('ability') && ability_card?(c)) }
    end
    @reward = {name:name, seat:seat, resume:@phase, cards:cards, choices:choices}
    @actor = name=='The Princess Trapped' ? 1-seat : seat
    @phase = :quest_choice
    order_reward_bottom if choices.empty?
  end

  def choose_reward(choice)
    r = @reward
    p = mine(r[:seat])
    case r[:name]
    when 'Dragonkin Menace' then find(choice)[:ready] = true
    when 'The Missing Diplomat'
      unless choice=='finish search'
        p[:hand] << p[:deck].delete_at(p[:deck].index(choice))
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
