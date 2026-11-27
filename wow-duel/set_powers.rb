module SetPowers
  HERO_COST = {'Gorebelly'=>1,'Litori Frostburn'=>2,'Moonshadow'=>3,'Timmo Shadestep'=>5,'Omedus the Punisher'=>3,'Boris Brightbeard'=>0}.freeze

  def hero_moves
    name = mine[:hero][:name]
    return [] unless mine[:power].zero? && funds(@actor) >= HERO_COST.fetch(name)
    targets = case name
              when 'Moonshadow','Gorebelly' then [nil]
              when 'Litori Frostburn' then characters.map { |c| c[:id] }
              when 'Omedus the Punisher' then @players.map { |p| p[:hero][:id] }
              when 'Timmo Shadestep' then @actor == @active ? spell_targets({'target'=>'exhausted ally'},@actor) : []
              when 'Boris Brightbeard'
                return [] unless @actor == @active
                characters.flat_map { |c| (0..funds(@actor)).map { |x| "#{c[:id]}:#{x}" } }
              end
    targets.map { |id| ['hero power', name, id].compact.join('|') }
  end

  def resolve_hero(seat,name,id)
    p = mine(seat)
    target = find(id)
    case name
    when 'Gorebelly' then p[:strike_discount] = 3
    when 'Litori Frostburn' then target[:frozen] = true if target
    when 'Boris Brightbeard'
      key, amount = id.split(':')
      heal(find(key),amount.to_i) if find(key)
    when 'Moonshadow'
      count = p[:hand].size
      p[:deck] = (p[:deck]+p[:hand]).shuffle(random: @rng)
      p[:hand] = p[:deck].pop(count)
    when 'Omedus the Punisher'
      owner = @players.find { |pl| pl[:hero].equal?(target) }
      damage([[target,7-owner[:hand].size]]) if owner
    when 'Timmo Shadestep'
      owner = @players.find { |pl| pl[:allies].include?(target) }
      if owner && !target[:ready]
        owner[:allies].delete(target)
        owner[:grave] << target[:name]
      end
    end
  end

  def ally_moves
    mine[:allies].flat_map do |ally|
      power = Duel::CARDS.dig(ally[:name],'power')
      next [] unless power && funds(@actor) >= power['cost']
      if %w[activate wound].include?(power['method'])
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
    ally[:damage] += 1 if power['method'] == 'wound'
    ally[:used] = @turn if power['method'] == 'once'
    if power['method'] == 'sacrifice'
      mine[:allies].delete(ally)
      mine[:grave] << ally[:name]
    end
  end

  def resolve_ally_power(seat,name,id)
    power = Duel::CARDS.fetch(name).fetch('power')
    return unless spell_targets(power,seat).include?(id)
    target = find(id)
    case power['effect']
    when 'area 1' then damage(field(1-seat).map { |c| [c,1] })
    when 'party heal 1' then field(seat).each { |c| heal(c,1) }
    when 'destroy ability' then remove_attachment(@attachments.find { |a| a[:id] == id })
    when 'destroy equipment' then destroy_equipment(id)
    when 'bounce ability'
      ability = @attachments.find { |a| a[:id] == id }
      @attachments.delete(ability)
      mine(ability[:owner])[:hand] << ability[:name]
    when 'heal all' then target[:damage] = 0
    when 'heal 2', 'heal 3' then heal(target,power['effect'].split.last.to_i)
    when 'exhaust' then target[:ready] = false
    when 'damage 5' then damage([[target,5]])
    when 'no protection' then target[:no_protection] = true
    when 'buff 2'
      target[:atk] += 2
      target[:turn_bonus] = target.fetch(:turn_bonus,0) + 2
    when 'destroy'
      owner = @players.find { |p| p[:allies].include?(target) }
      owner[:allies].delete(target)
      owner[:grave] << target[:name]
    when 'exhaust armor'
      @players.flat_map { |p| p[:armor] }.find { |e| e[:id] == id }[:ready] = false
    when 'draw' then resolve(['draw trigger',seat,name,nil])
    end
  end

  def heal(c,amount)
    c[:damage] = [0,c[:damage]-amount].max
  end

  def refresh_army(p)
    army = p[:allies]
    %w[Elusive Protector].zip(['Sentry Gwynn','Treesong']).each do |keyword,name|
      present = keyword == 'Protector' && @attachments.any? { |a| a[:owner]==@players.index(p) && a[:name]=='Stalwart Protector' }
      present ||= army.any? { |c| c[:name] == name }
      hero = p[:hero]
      next if keyword == 'Protector' && hero[:warrax_bonus]
      present ? (hero[:keys] |= [keyword]) : hero[:keys].delete(keyword)
    end
    owner = @players.index(p)
    shout = @attachments.count { |a| a[:owner] == owner && a[:name] == 'Battle Shout' } -
            @attachments.count { |a| a[:owner] != owner && a[:name] == 'Demoralizing Shout' } + @rallies[owner]
    keywords = []
    keywords << 'Elusive' if @attachments.any? { |a| a[:name] == 'From the Shadows' }
    keywords << 'Ferocity' if @attachments.any? { |a| a[:name] == 'Lust for Battle' }
    army.each do |c|
      c[:atk] += shout-c.fetch(:shout,0)
      c[:shout] = shout
      base = Duel::CARDS.dig(c[:name],'keywords') || c[:keys]
      intrinsic = c[:name] == 'Thunderhead Hippogryph' ? [Duel::HERO_DATA[p[:hero][:name]].first == 'Alliance' ? 'Elusive' : 'Ferocity'] : []
      # Preserve fixture-specific powers on cards whose identity was supplied by a caller.
      if c.key?(:turn_bonus)
        c[:keys] = (base + keywords + intrinsic + Array(c[:temporary_keys])).uniq
      end
      atk, health = case c[:name]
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
    when 'player' then %w[P1 P2]
    when 'exhausted ally' then allies.reject { |c| c[:ready] }.map { |c| c[:id] }
    when 'character' then characters.map { |c| c[:id] }
    when 'ally' then allies.map { |c| c[:id] }
    when 'damaged ally' then allies.select { |c| c[:damage].positive? }.map { |c| c[:id] }
    when 'friendly ally' then mine(seat)[:allies].map { |c| c[:id] }
    when 'armor' then @players.flat_map { |p| p[:armor].map { |c| c[:id] } }
    when 'armor or weapon' then @players.flat_map { |p| (p[:armor]+p[:weapons]).map { |e| e[:id] } }
    when 'ability permanent' then @attachments.map { |c| c[:id] }
    when 'ability link'
      @chain.filter_map { |op,_,name,_,id| id if op == 'play' && %w[ability instant].include?(Duel::CARDS[name]['type']) }
    when 'none' then [nil]
    end
  end

  def attack_allowed?(attacker, defender)
    attacker && defender && !defender[:keys].include?('Elusive') && attacker[:ready] && !attacker[:frozen] &&
      !Duel::CARDS.dig(attacker[:name],'cannot_attack') &&
      !@attachments.any? { |a| a[:host] == attacker[:id] && a[:name] == 'Interest You in a Pint?' }
  end

  def remove_attachment(a)
    @attachments.delete(a)
    mine(a[:owner])[:grave] << a[:name]
  end

  def resolve_set_spell(card, seat, name, id)
    p = mine(seat)
    unless spell_targets(card,seat).include?(id)
      p[:grave] << name
      return
    end
    target = find(id)
    case card['effect']
    when 'weapon boost' then p[:weapon_boost] = p.fetch(:weapon_boost,0) + 3
    when 'weapon damage'
      w = p[:weapons].first
      attack = w ? Duel::CARDS[w[:name]]['attack'] + p.fetch(:weapon_boost,0) : 0
      damage([[target,1+attack]])
    when 'ongoing'
      @serial += 1
      @attachments << {id:"P#{@serial}",name:name,owner:seat,host:nil}
      return
    when 'rally' then @rallies[seat] += 1
    when 'attach'
      @serial += 1
      @attachments << {id: "P#{@serial}",name: name,owner: seat,host: id}
      damage([[target,card['hit']]]) if card.fetch('hit',0).positive?
      return
    when 'heal' then heal(target,card['amount'])
    when 'party heal' then field(seat).each { |c| heal(c,card['amount']) }
    when 'unpreventable' then target[:damage] += card['amount']
    when 'draw'
      owner = id == 'P1' ? 0 : 1
      card['amount'].times do
        drawn = mine(owner)[:deck].pop
        if drawn
          mine(owner)[:hand] << drawn
        else
          @result = "Player #{2-owner} wins by decking."
          break
        end
      end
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
      i = @chain.index { |l| l[4] == id }
      interrupted = @chain.delete_at(i)
      mine(interrupted[1])[:grave] << interrupted[2]
    when 'dispel' then remove_attachment(@attachments.find { |a| a[:id] == id })
    when 'shatter' then destroy_equipment(id)
    when 'charge'
      target[:ready] = false
      drawn = p[:deck].pop
      drawn ? p[:hand] << drawn : @result = "Player #{2-seat} wins by decking."
    when 'execute', 'rescue'
      owner = @players.find { |pl| pl[:allies].include?(target) }
      owner[:allies].delete(target)
      owner[card['effect'] == 'execute' ? :grave : :hand] << target[:name]
    when 'freeze' then damage([[target,3]], freeze_targets: true)
    when 'frost nova' then damage(field(1-seat).map { |c| [c,1] }, freeze_targets: true)
    end
    p[:grave] << name
  end

  def targeted_entry?(name)
    %w[ping bounce].include?(Duel::CARDS[name]['trigger_effect']) || Duel::CARDS[name]['trigger_effect'].start_with?('break ')
  end

  def entry_targets(name)
    case Duel::CARDS[name]['trigger_effect']
    when 'ping' then characters.map { |c| c[:id] }
    when 'bounce' then @players.flat_map { |p| p[:allies].map { |c| c[:id] } }
    when 'break armor' then @players.flat_map { |p| p[:armor].map { |c| c[:id] } }
    when 'break equipment' then @players.flat_map { |p| (p[:armor]+p[:weapons]).map { |c| c[:id] } }
    end
  end

  def apply_entry(name,id)
    if Duel::CARDS[name]['trigger_effect'] == 'bounce'
      c = find(id)
      owner = @players.find { |p| p[:allies].include?(c) }
      owner[:allies].delete(c)
      owner[:hand] << c[:name]
    else
      destroy_equipment(id)
    end
  end

  def resolve_trigger(seat,name,id)
    effect = Duel::CARDS[name]['trigger_effect']
    target = find(id)
    case effect
    when 'ready self' then target[:ready] = true if target
    when 'ready arms'
      mine(seat)[:hero][:ready] = true
      mine(seat)[:weapons].each { |w| w[:ready] = true }
    when 'heal self 1','heal self 2' then heal(target,effect[-1].to_i) if target
    when 'heal party 1','heal party 3' then field(seat).each { |c| heal(c,effect[-1].to_i) }
    when 'ping' then damage([[target,1]]) if target
    else
      return unless entry_targets(name).include?(id)
      @entry_resume,@entry_name,@entry_target = @phase,name,id
      @phase,@actor = :optional_entry,seat
    end
  end

  def collect_triggers(step)
    @trigger_resume = step
    @trigger_groups = [@active,1-@active].map do |seat|
      events = []
      if step == :ready && seat == @active
        @attachments.each do |a|
          next unless a[:owner] == seat && Duel::CARDS[a[:name]]['tick']
          events << {id:a[:id], link:['periodic damage',seat,a[:name],a[:host]]}
        end
      end
      mine(seat)[:allies].each do |a|
        timing = Duel::CARDS.dig(a[:name],'trigger')
        fires = case step
                when :ready then timing == 'each start' || (timing == 'own start' && seat == @active)
                when :end then timing == 'own end' && seat == @active
                when :attack then timing == 'enemy attack' && seat != @active
                when :defend then timing == 'defend' && @combat.last == a[:id]
                end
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
      return @phase = :order_triggers unless @waiting_ticks.empty?
      return window(@trigger_resume) if @trigger_groups.empty?
      @actor,@waiting_ticks = @trigger_groups.shift
    end
  end

  def enqueue_tick(event)
    @waiting_ticks.delete(event)
    @chain << event[:link]
  end
end
