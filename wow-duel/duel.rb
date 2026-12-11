require 'json'
require_relative 'deck_rules'

require_relative 'set_powers'
require_relative 'azeroth_combat_powers'
require_relative 'damage_events'
require_relative 'quest_rewards'
require_relative 'equipment_powers'
require_relative 'ongoing_triggers'
require_relative 'battle_triggers'
require_relative 'talents_and_totems'
require_relative 'control_and_replacements'
require_relative 'portal_powers'
require_relative 'outland_powers'
require_relative 'dark_portal_effects'

class Duel
  extend DeckRules
  include AzerothCombatPowers
  include SetPowers
  include DamageEvents
  include QuestRewards
  include EquipmentPowers
  include OngoingTriggers
  include BattleTriggers
  include TalentsAndTotems
  include PortalPowers
  include DarkPortalEffects
  include OutlandPowers
  prepend ControlAndReplacements

  # A card's graveyard identity lasts for exactly one visit to that zone.
  class Graveyard < Array
    def initialize
      super
      @serial = 0
    end

    def <<(name)
      @serial += 1
      entry = String.new(name)
      entry.instance_variable_set(:@grave_key, "#{name} ##{@serial}")
      super(entry)
    end

    def exiled
      @exiled ||= []
    end

    def exile(key)
      card=take(key)
      exiled << card if card
      card
    end

    def key(entry) = entry.instance_variable_get(:@grave_key)
    def take(key)
      i = index { |entry| self.key(entry) == key }
      String.new(delete_at(i)) if i
    end
  end
  CARDS = %w[cards.json outland_cards.json].each_with_object({}) do |file, catalog|
    catalog.merge!(JSON.parse(File.read(File.join(__dir__, file))))
  end.freeze
  HERO_DATA = {
    'Anduin Lothar'=>['Alliance','Warrior',30], 'Blaine Roberts'=>['Alliance','Warrior',30],
    'Grennan Stormspeaker'=>['Horde','Shaman',29], 'Dizdemona'=>['Alliance','Warlock',28],
    'Graccus'=>['Alliance','Paladin',29],
    'Elendril'=>['Alliance','Hunter',28], 'Kayleitha'=>['Horde','Rogue',27], 'Thangal'=>['Horde','Druid',28],
    'Sen’zir Beastwalker'=>['Horde','Hunter',28], 'Radak Doombringer'=>['Horde','Warlock',28],
    'Warrax'=>['Alliance','Warrior',30], 'Ta’zo'=>['Horde','Mage',25],
    'Litori Frostburn'=>['Alliance','Mage',25], 'Moonshadow'=>['Alliance','Druid',27],
    'Timmo Shadestep'=>['Alliance','Rogue',27], 'Omedus the Punisher'=>['Horde','Priest',26],
    'Boris Brightbeard'=>['Alliance','Priest',26], 'Gorebelly'=>['Horde','Warrior',30],
    "Anchorite Kalinna"=>["Alliance", "Priest", 26],
    "Grumpherys"=>["Alliance", "Hunter", 28],
    "Nathressa Darkstrider"=>["Alliance", "Rogue", 27],
    "Phadalus the Enlightened"=>["Alliance", "Shaman", 28],
    "Ruby Gemsparkle"=>["Alliance", "Mage", 25],
    "Savin Lightguard"=>["Alliance", "Paladin", 29],
    "Telrander"=>["Alliance", "Druid", 27],
    "Victoria Jaton"=>["Alliance", "Warrior", 30],
    "Zenith Shadowforce"=>["Alliance", "Warlock", 28],
    "Aleyah Dawnborn"=>["Horde", "Paladin", 29],
    "Azarak Wolfsblood"=>["Horde", "Hunter", 28],
    "Bulkas Wildhorn"=>["Horde", "Warrior", 31],
    "Daspien Bladedancer"=>["Horde", "Rogue", 27],
    "Haruka Skycaller"=>["Horde", "Shaman", 28],
    "Mojo Mender Ja'nah"=>["Horde", "Priest", 26],
    "Morganis Blackvein"=>["Horde", "Mage", 25],
    "Morova of the Sands"=>["Horde", "Druid", 28],
    "Pagatha Soulbinder"=>["Horde", "Warlock", 28],
    "Deacon Markus Hallow" => ["Alliance", "Priest", 26],
    "Fillet, Kneecapper Extraordinaire" => ["Alliance", "Warrior", 30],
    "Kana Nassis" => ["Alliance", "Hunter", 28],
    "Ozzati" => ["Alliance", "Mage", 25],
    "Yanna Dai'shalan" => ["Alliance", "Druid", 27],
    "Harrigan Soulsunder" => ["Horde", "Warlock", 28],
    "Indalamar" => ["Horde", "Warrior", 30],
    "Mojo Shaper Ojo'mon" => ["Horde", "Shaman", 28],
    "Nathadan" => ["Horde", "Paladin", 29],
    "Moala Stonebinder" => ["Alliance", "Shaman", 28],
    "Rotun Daggerhand" => ["Alliance", "Rogue", 27],
    "Thatia Truthbringer" => ["Alliance", "Paladin", 29],
    "Raesa Morningstar" => ["Horde", "Priest", 26],
    "Mazar" => ["Alliance", "Warlock", 28],
    "Cul Rendhoof" => ["Horde", "Druid", 28],
    "Exaura the Cryptkeeper" => ["Horde", "Mage", 25],
    "Zomm Hopeslayer" => ["Horde", "Rogue", 27],
    "Ona Skyshot" => ["Horde", "Hunter", 29],
  }.freeze
  HEROES = HERO_DATA.keys.freeze
  def self.load_deck(path)
    counts = JSON.parse(File.read(path))
    raise ArgumentError, 'Use a JSON object of card names and copy counts' unless counts.is_a?(Hash)
    hero = HEROES.first
    if counts.key?('hero') || counts.key?('cards')
      hero = counts.fetch('hero')
      counts = counts.fetch('cards')
      raise ArgumentError, 'Unsupported hero' unless HEROES.include?(hero)
      raise ArgumentError, 'Expected card counts' unless counts.is_a?(Hash)
    end
    errors=deck_errors(hero,counts)
    raise ArgumentError, errors.join(". ") unless errors.empty?
    cards=counts.flat_map { |name,n| [name]*n }
    [hero, cards]
  end

  def self.deck(path) = load_deck(path).last

  attr_reader :actor, :phase, :result, :revision, :turn, :log
  def initialize(decks, rng: Random.new, heroes: [HEROES.first, HEROES.first])
    @rng = rng
    @players = decks.each_with_index.map do |deck, i|
      hero = {id: "H#{i+1}", name: heroes.fetch(i), atk: 0, hp: HERO_DATA.fetch(heroes[i])[2], damage: 0, ready: true, born: 0, keys: []}
      {deck: deck.shuffle(random: rng), hand: [], resources: [], spent: 0, quests: [], armor: [], weapons: [], items: [], power: 0, allies: [], grave: Graveyard.new, hero: hero}
    end
    @actor = rng.rand(2)
    @phase = :choose
    @turn = @revision = @serial = @passes = 0
    @mulligans = []
    @delayed_returns = []
    @attachments = []
    @rallies = [0,0]
    @chain = []
    @plays = []
    @log = []
  end

  def mine(i = @actor) = @players.fetch(i)
  def field(i) = [mine(i)[:hero]] + mine(i)[:allies]
  def characters = field(0) + field(1)
  def find(id) = characters.find { |c| c[:id] == id }
  def funds(i) = mine(i)[:resources].size - mine(i)[:spent]
  def hand_limit(seat)
    [0,7-4*@players.sum { |pl| pl[:items].count { |e| e[:name]=="Jin'do's Bag of Whammies" } } + @attachments.select { |a| a[:host]==mine(seat)[:hero][:id] }.sum { |a| CARDS[a[:name]].fetch('hand_bonus',0) }].max
  end

  def play_cost(card)
    tax = 0
    if %w[ability instant].include?(card['type']) || card['totem']
      tax = mine(1-@actor)[:allies].count { |a| a[:name]=='Morfiel' }
      tax += @attachments.count { |a| a[:host]==mine[:hero][:id] && a[:name]=='Curse of Tongues' }
    end
    if %w[ability instant].include?(card['type']) || card['totem']
      tax -= [mine.fetch(:illumination_discount,0),[0,card['cost']-1].max].min
      if mine.fetch(:staff_discounts,0)>0
        tax -= mine[:staff_discounts]*mine[:grave].count(CARDS.key(card))
      end
    end
    if ['Dark Portal-169E','Dark Portal-222E'].include?(card['printing'])
      tax-=mine[:allies].count { |a| c=CARDS[printed_name(a)]; !c['token'] && c['faction']==card['faction'] }
    end
    tax-=mine.fetch(:jar_discount,0) if card['pet']
    if card['ability_tag'].to_s.start_with?('Restoration')
      tax-=[portal_attachments(@actor,'Tree of Life').size,[card['cost']+tax-1,0].max].min
    end
    tax -= mine[:grave].count(card['grave_discount']) if card['grave_discount']
    if card['type']=='ally'
      diplomacy = @attachments.count { |a| a[:owner]==@actor && a[:name]=='Diplomacy' }
      tax -= [diplomacy,[card['cost']-1,0].max].min
    end
    tax -= mine.fetch(:cuffs_discount,0) if mine[:cuffs_turn]==@turn && (%w[ability instant].include?(card['type']) || card['totem'])
    return [0,card['cost']+tax].max unless card['elemental']
    reduction = @attachments.count { |a| a[:owner]==@actor && a[:name]=='Elemental Focus' }
    [0,[1,card['cost']-reduction].max+tax].max
  end

  def basic? = @actor == @active && @phase == :action && @chain.empty?
  def eligible?(name, target) = target && (name != 'Requite' || target[:damage].positive?)
  def legal
    return [] if @result
    case @phase
    when :card_choice then return @card_choice[:options].map { |v| "choose effect|#{v}" }
    when :recover_pet then return spell_targets({'target'=>'buried pet'},@actor).map { |key| "recover pet|#{key}" }
    when :reclaim then return ['pay to reclaim','decline reclaim']
    when :quest_choice,:quest_bottom then return @reward[:choices].map { |c| "quest choice|#{c}" }
    when :entry_target then return entry_targets(@entry_name).map { |id| "target entry|#{id}" }
    when :optional_entry then return %w[apply decline_effect]
    when :order_triggers then return @waiting_ticks.map { |a| "queue|#{a[:id]}" }
    when :trigger_targets
      return characters.permutation(2).map { |up, down| "Abbie trigger|#{up[:id]}|#{down[:id]}" }
    when :choose then return %w[first second]
    when :mulligan then return %w[keep mulligan]
    when :effect_discard then return mine[:hand].uniq.map { |name| "effect discard|#{name}" }
    when :quest_discard then return mine[:hand].uniq.map { |name| "quest discard|#{name}" }
    when :discard then return mine[:hand].uniq.map { |name| "discard|#{name}" }
    when :strike_attack, :strike_defend
      choices = strike_options(@actor)
      return ['skip'] + (choices.size==1 ? ['strike'] : choices.map { |w| "strike|#{w[:id]}" })
    when :prevent
      ready = mine[:armor].select { |a| a[:ready] }
      moves = ['take damage']
      moves.concat(ready.size == 1 ? ['use armor'] : ready.map { |a| "use armor|#{a[:id]}" })
      moves << 'use shield first' if mine[:hero].fetch(:shield,0).positive?
      return moves
    when :uniqueness then return @conflict.map { |w| "destroy|#{w[:id]}" }
    when :protect
      return ['decline'] + protectors.map { |c| "protect|#{c[:id]}" }
    end
    moves = ['pass'] + final_power_moves + battle_power_moves + ally_moves + equipment_moves + additional_power_moves
    @attachments.each { |a| moves << "cash agate|#{a[:id]}" if a[:name]=='Mana Agate' && a[:owner]==@actor && funds(@actor)>=1 }
    if HERO_COST.key?(mine[:hero][:name])
      moves.concat(hero_moves)
    elsif mine[:hero][:name] == 'Warrax'
      moves << 'Warrax flip' if mine[:power].zero? && funds(@actor) >= 1
    elsif mine[:hero][:name] == 'Ta’zo'
      if @actor == @active && mine[:power].zero? && funds(@actor) >= 3
        characters.each { |c| moves << "Ta’zo flip|#{c[:id]}" }
      end
    elsif mine[:hero][:name] == 'Blaine Roberts'
      if mine[:power].zero? && funds(@actor) >= 2
        @players.flat_map { |p| p[:armor]+p[:items] }.each { |e| moves << "Blaine flip|#{e[:id]}" }
      end
    elsif basic? && funds(@actor) >= 3 && mine[:power] < 2
      moves << (mine[:power].zero? ? 'battle cry' : 'strength')
    end
    mine[:quests].uniq.each do |name|
      card = CARDS.fetch(name)
      next if funds(@actor) < [0,card['cost']-mine.fetch(:quest_reduction,0)].max
      targets = quest_choices(name,card)
      targets.each { |id| moves << ['complete',name,id].compact.join('|') }
    end
    grave_cards=mine[:grave].uniq.select { |n| mine[:readiness_turn]==@turn && ability_card?(n) }
    if @attachments.any? { |a| a[:owner]==@actor && a[:name]=='Greed Before Need' }
      grave_cards += @players.flat_map.with_index { |player,owner| owner!=@actor ? player[:grave].uniq.select { |n| %w[armor weapon item].include?(CARDS[n]['type']) } : [] }
    end
    weapons_in_hand = mine[:hand].uniq.select { |name| CARDS.fetch(name)['type'] == 'weapon' }
    grave_allies=mine[:allies].any? { |a| a[:name]=='Dramla Lifebender' } ? mine[:grave].select { |n| CARDS[n]['type']=='ally' } : []
    (mine[:hand]+grave_allies+grave_cards).uniq.each do |name|
      card = CARDS.fetch(name)
      moves << "resource|#{name}" if basic? && !@placed && mine[:hand].include?(name)
      if card['type'] == 'quest'
        moves << "place quest|#{name}" if basic? && !@placed
        next
      end
      next if mine[:last_card_turn]==@turn && @attachments.any? { |a| a[:name]=='Slow' && a[:host]==mine[:hero][:id] }
      if basic? && card['resource_payment'] && mine[:resources].size>=card['resource_payment'] && !Array(@forbidden_names).include?(name) && !@attachments.any? { |a| a[:owner]==@actor && a[:name]=='Ice Block' } && mine[:fang_turn]!=@turn
        moves << "play|#{name}|destroy resources"
      end
      next if Array(@forbidden_names).include?(name)
      next if @attachments.any? { |a| a[:owner]==@actor && a[:name]=='Ice Block' }
      next if mine[:no_abilities]==@turn && ability_card?(name)
      next if card['requires_stealth'] && !mine[:hero][:keys].include?('Stealth')
      next if mine[:fang_turn] == @turn
      if basic? && name == 'Heroic Throw'
        weapons_in_hand.each do |w|
          characters.each { |c| moves << "throw weapon|#{w}|#{c[:id]}" }
        end
      end
      affordable = funds(@actor)+mine.fetch(:card_discount,0) >= play_cost(card)
      affordable ||= name=='Freezing Trap' && (funds(@actor)>=play_cost(card) || defending_ready?(@actor))
      affordable ||= name=='Silencing Shot' && (funds(@actor)>=play_cost(card) || mine[:weapons].any? { |w| Duel::CARDS[w[:name]]['slot']=='Ranged' && w[:ready] })
      affordable ||= card['target'].to_s.start_with?('trap ') && defending_ready?(@actor)
      if card['grave_payment'] && basic? && mine[:grave].count { |n| CARDS[n]['type']=='ally' }>=card['grave_payment']
        moves << "play|#{name}|remove allies"
      end
      affordable ||= name=='Shield Bash' && ready_shields(@actor).any?
      next unless affordable && (basic? || (card['type']=='ally' && mine[:instant_ally_turn]==@turn && mine[:hand].include?(name)) || (card['type']=='weapon' && mine[:instant_weapons_turn]==@turn) || card['instant'] || card['type'] == 'instant' || mine[:weapons].any? { |w| w[:name]=='Hand of Edward the Odd' })
      next if name == 'On Your Feet' && @actor == @active
      moves << "play|#{name}|from graveyard" if grave_cards.include?(name) && affordable && (basic? || card['instant'] || card['type']=='instant')
      if card['target']
        spell_targets(card,@actor).each { |id| moves << ['play',name,id].compact.join('|') }
      elsif %w[ally weapon armor item].include?(card['type']) || card['effect'] == 'area damage'
        moves << "play|#{name}"
      elsif card['effect'] == 'destroy equipment'
        @players.each do |p|
          equipment(p).select { |e| equipment_targetable?(e,@actor) }.each { |e| moves << "play|#{name}|#{e[:id]}" }
        end
      elsif ['destroy ally', 'return ally', 'exhaust ally'].include?(card['effect'])
        @players.flat_map { |p| p[:allies] }.each { |c| moves << "play|#{name}|#{c[:id]}" }
      else
        characters.each { |c| moves << "play|#{name}|#{c[:id]}" if eligible?(name, c) }
      end
    end
    grave_allies.uniq.each { |n| moves << "play|#{n}|from graveyard" if mine[:hand].include?(n) && moves.include?("play|#{n}") }
    if basic?
      field(@actor).each do |a|
        next if funds(@actor) < attack_tax(a,@actor)
        next if CARDS.dig(a[:name], 'cannot_attack')
        next unless a[:ready] && (a[:born] < @turn || a[:keys].include?('Ferocity'))
        defenders=field(1-@actor)+mine[:allies].select { |c| c[:name]=='Gamon' && !c.equal?(a) }
        defenders.each { |d| moves << "attack|#{a[:id]}|#{d[:id]}" if attack_allowed?(a,d)  }
      end
    end
    moves.concat(borrowed_moves) unless @borrowing
    moves.reject! { |m| m.start_with?('smash|') && find(m.split('|')[1])[:printed_name] }
    if basic? && moves.any? { |m| m.start_with?('attack|') && (c=find(m.split('|')[1])) && (c[:mocked_turn]==@turn || c[:must_attack]==@turn || mine[:shout_turn]==@turn) }
      moves.delete('pass')
    end
    moves
  end

  def protectors
    a = find(@combat.first)
    defender_seat=field(@active).include?(find(@combat.last)) ? @active : 1-@active
    return [] unless a && !a[:keys].include?('Stealth') && !mine(@active)[:allies].any? { |c| c[:name] == 'Hannah the Unstoppable' }
    field(defender_seat).select { |c| !c[:printed_name] && c[:ready] && !c[:no_protection] && !(c[:no_attack_until] && c[:no_attack_until]>=@turn) && !@attachments.any? { |a| a[:host]==c[:id] && a[:name]=='Cyclone' } && (c[:id] != @combat.last || c[:name]=='Ubel Sternbrow') && (c[:keys].include?('Protector') || (c[:name]=='Old Bones' && @combat.last==mine(1-@active)[:hero][:id]) || @attachments.any? { |a| a[:host] == c[:id] && a[:name] == 'Guard Duty' }) }
  end

  def act(seat, move)
    raise ArgumentError, 'Illegal move' unless seat == @actor && legal.include?(move)
    if move.start_with?('borrow ')
      op,key,detail=move.split('|',3)
      name,argument=detail.split('~',2)
      return borrow_power(find(key),name) { act(seat,[op.delete_prefix('borrow '),key,argument].compact.join('|')) }
    end
    exhaust_watches=@attachments.filter_map do |a|
      [a,find(a[:host])] if ['Anesthetic Poison','Blessing of Divinity'].include?(a[:name]) && find(a[:host])&.dig(:ready)
    end
    ready_graysons = @players.each_with_index.flat_map { |p,i| p[:allies].filter_map { |c| [i,c] if c[:name]=='Lord Grayson Shadowbreaker' && c[:ready] } }
    op, x, y = move.split('|')
    hands_before=@players.map { |p| p[:hand].tally } if @attachments.any? { |a| a[:name]=='Evocation' }
    @revision += 1
    @passes = 0 unless op == 'pass'
    case op
    when 'resource', 'place quest'
      remove_from_hand(x)
      x=String.new(x)
      mine[:resources] << x
      @placed = true
      if op == 'place quest'
        if x=='Lazy Peons'
          mine[:resources].unshift(mine[:resources].pop)
          mine[:spent]+=1
        end
        mine[:quests] << x
        @log << "P#{seat+1} placed #{x} face up in the resource row."
      else
        @log << "P#{seat+1} placed a face-down resource."
      end
    when 'choose effect'
      decision, @card_choice = @card_choice, nil
      @phase,@actor = decision.values_at(:resume,:priority)
      decision[:apply].call(x)
    when 'recover pet'
      mine[:hand] << mine[:grave].take(x)
      window(@pet_resume)
    when 'pay to reclaim','decline reclaim'
      if op=='pay to reclaim'
        mine[:spent] += 2
        @delayed_returns << [seat,@reclaim_key]
      end
      window(@reclaim_resume)
    when 'quest choice' then choose_reward(x)
    when 'queue'
      enqueue_tick(@waiting_ticks.find { |a| a[:id] == x })
      continue_triggers unless @phase==:card_choice
    when 'target entry'
      @chain << ['ally trigger',seat,@entry_name,x]
      window(:action)
    when 'apply','decline_effect'
      apply_entry(@entry_name,@entry_target) if op == 'apply'
      window(@entry_resume)
    when 'Abbie trigger'
      @chain << [op, seat, x, y, "L#{@revision}"]
      @log << public_link(@chain.last)
      window(:action)
    when 'first', 'second'
      @active = @actor = op == 'first' ? seat : 1-seat
      @players.each { |p| p[:hand] = p[:deck].pop(7) }
      @phase = :mulligan
    when 'keep', 'mulligan'
      @mulligans << [seat, op]
      @log << "P#{seat+1} chose to #{op}."
      if @mulligans.size == 2
        @mulligans.each do |i, decision|
          next if decision == 'keep'
          p = mine(i)
          p[:deck] = (p[:deck] + p[:hand]).shuffle(random: @rng)
          p[:hand] = p[:deck].pop(7)
        end
        start_turn
      else
        @actor = 1-seat
      end
    when 'pass'
      @passes += 1
      if @passes == 2
        @passes = 0
        @actor = @active
        @chain.empty? ? advance : resolve(@chain.pop)
      else
        @actor = 1-seat
      end
    when 'use shield first'
      packet = @packets.find { |c,_| c.equal?(mine[:hero]) }
      absorbed = [packet[1],mine[:hero][:shield]].min
      mine[:hero][:shield] -= absorbed
      packet[1] -= absorbed
      continue_damage if packet[1].zero?
    when 'take damage', 'use armor'
      if op == 'use armor'
        armor = mine[:armor].find { |a| a[:ready] && (!x || a[:id]==x) }
        portal_exhaust_armor(seat,armor)
        packet = @packets.find { |c, _| c.equal?(mine[:hero]) }
        defense = CARDS[armor[:name]]['defense'] + armor.fetch(:bones,0)
        defense += armor.fetch(:def_counters,0) + 2*portal_attachments(seat,'Strength of Arms').size
        defense += mine[:hero][:damage] if armor[:name]=='Aegis of the Blood God'
        defense += @attachments.count { |a| a[:owner]==seat && a[:name]=='Natural Defenses' } unless forms(seat).empty?
        defense += @attachments.count { |a| a[:owner]==seat && ['Stoneform','Moonkin Form'].include?(a[:name]) }
        packet[1] = [0,packet[1]-defense].max
        @shield_decisions.unshift(seat) if packet[1].positive? && mine[:armor].any? { |a| a[:ready] }
      end
      continue_damage
    when 'destroy'
      if (pet=mine[:allies].find { |a| a[:id]==x })
        destroy_ally(pet)
      elsif (a=@attachments.find { |item| item[:id]==x })
        remove_attachment(a)
      else
        destroy_equipment(x)
      end
      @conflict = portal_conflict(mine)
      window(@conflict_resume) if @conflict.empty?
    when 'skip', 'strike'
      if op == 'strike'
        w = strike_options(seat).find { |item| !x || item[:id]==x }
        (@strike_weapons ||= {})[seat] ||= []
        @strike_weapons[seat]<<w
        @striking[seat] = w
        strike_triggers(seat,w)
        w[:ready] = false
        mine[:spent] += strike_cost(mine,w)
        w.delete(:twig_discount)
        mine.delete(:strike_discount) unless CARDS[w[:name]]['slot']=='Ranged'
        @chain << ['ranged strike',seat,nil,nil] if CARDS[w[:name]]['slot']=='Ranged'
        @chain << ['truesilver shield',seat,nil,nil] if w[:name]=='Truesilver Champion'
        queue_form_loss(seat)
        added=weapon_attack(mine,w)
        @strike_bonus[seat]=@strike_bonus.fetch(seat,0)+added
        mine[:hero][:atk]+=added
        if dual_wield?(mine) && CARDS[w[:name]]['slot']!='Ranged' && @strike_weapons[seat].size==1 && strike_options(seat).any? { |other| CARDS[other[:name]]['slot']!='Ranged' }
          check_damage
          return
        end
      end
      step = @phase == :strike_attack ? :attack : :defend
      window(step)
      collect_triggers(step)
    when 'effect discard'
      remove_from_hand(x)
      mine[:grave] << x
      battle_trigger(1-seat,'Pact of Shadow',targets:outland_targets('Pact of Shadow',1-seat))
      @discard_remaining -= 1
      window(@discard_resume) if @discard_remaining.zero? || mine[:hand].empty?
    when 'quest discard'
      remove_from_hand(x)
      mine[:grave] << x
      battle_trigger(1-seat,'Pact of Shadow',targets:outland_targets('Pact of Shadow',1-seat))
      window(@quest_resume)
    when 'discard'
      remove_from_hand(x)
      mine[:grave] << x
      battle_trigger(1-seat,'Pact of Shadow',targets:outland_targets('Pact of Shadow',1-seat))
      finish_turn if mine[:hand].size <= hand_limit(@actor)
    when 'decline', 'protect'
      if op == 'protect'
        find(x)[:ready] = false
        @protecting_id = x
        @combat[1] = x
        if mine[:hero][:id]==x
          @attachments.select { |a| a[:owner]==seat && a[:name]=='Sacred Duty' }.each do
            @chain << ['sacred duty heal',seat,x,nil]
          end
        end
        @log << "#{x} protects."
      end
      strike_window(:defend)
    else
      case op
      when 'attack'
        mine[:spent] += attack_tax(find(x),seat)
      when 'invoke'
        x,y = pay_additional_power(x,y)
      when 'complete'
        mine[:items].count { |item| item[:name]=="Penelope's Rose" }.times { battle_trigger(seat,"Penelope's Rose") }
        mine[:completed_quest_turn] = @turn
        pay_quest_extra(x,y)
        mine[:quests].delete_at(mine[:quests].index(x)) unless ['Lazy Peons',"Corki's Ransom",'When Smokey Sings, I Get Violent'].include?(x)
        mine[:spent] += [0,CARDS[x]['cost']-(mine.delete(:quest_reduction)||0)].max
      when 'cash agate'
        remove_attachment(@attachments.find { |a| a[:id] == x })
        mine[:spent] += 1
      when 'keep equipment'
        mine[:spent]+=6
        equipment(mine).find { |e| e[:id]==x }[:ready]=false
        start_concession(seat)
      when 'unleash souls'
        mine[:spent]+=7
        mine[:allies].delete(find(x))
      when 'charm' then find(x)[:ready]=false
      when 'consume resources'
        y.split('~').each { |key| destroy_resource(key) }
      when 'link soul' then find(y)[:damage]+=1
      when 'consume allies'
        find(x)[:ready]=false
        select_grave_cost(seat,3,'ally')
      when 'gamble'
        find(x)[:ready]=false
        mine[:spent]+=1
        remove_from_hand(y)
        mine[:grave] << y
      when 'purify grave' then mine[:spent]+=1
      when 'smash' then find(x)[:ready]=false
      when 'add bone'
        mine[:grave].exile(y)
      when 'use equipment'
        item = equipment(mine).find { |a| a[:id]==x }
        pay_equipment(item)
        x = [item[:name],item[:id]].join('~')
      when 'use ally'
        source_key=x
        source = find(x)
        pay_ally_power(source)
        x = source[:name]
      when 'hero power'
        mine[:power] = 1
        if x=='Mazar'
          pet,y=y.split('~',2)
          mine[:grave].exile(pet)
        end
        mine[:spent]+=y.to_i if x=='Zomm Hopeslayer' 
        if x=='Mazar'
          pet,y=y.split('~',2)
          mine[:grave].exile(pet)
        end
        mine[:spent]+=y.to_i if x=='Zomm Hopeslayer' 
        if x=='Radak Doombringer'
          pet_id,target = y.split(':')
          pet = find(pet_id)
          cost = CARDS[pet[:name]]['cost']
          destroy_ally(pet)
          mine[:spent] += cost
          y = "#{target}:#{cost}"
        end
        mine[:hero][:damage] += y.split(':').last.to_i if x == 'Dizdemona'
        mine[:spent] += case x
                        when 'Anchorite Kalinna' then ability_cost_by_id(y)
                        when 'Boris Brightbeard','Azarak Wolfsblood' then y.split(':').last.to_i
                        else HERO_COST.fetch(x)
                        end
      when 'Warrax flip', 'Ta’zo flip'
        mine[:power] = 1
        mine[:spent] += op == 'Warrax flip' ? 1 : 3
      when 'Blaine flip'
        mine[:power] = 1
        mine[:spent] += 2
      when 'battle cry', 'strength'
        mine[:power] += 1
        mine[:spent] += 3
      when 'throw weapon'
        remove_from_hand(x)
        mine[:grave] << x
        remove_from_hand('Heroic Throw')
        op, x = 'play', 'Heroic Throw'
      when 'play'
        if mine[:hand].include?(x) && y!='from graveyard'
          remove_from_hand(x)
        else
          grave_owner=@players.index { |pl| pl[:grave].include?(x) } || seat
          @players[grave_owner][:grave].delete_at(@players[grave_owner][:grave].index(x))
          source_key=grave_owner
          y=nil if y=='from graveyard'
        end
        if x=='Sever the Cord'
          sacrifice,target = y.split(':')
          sacrifice_ally(seat,find(sacrifice))
          y = target
        end
        cost = play_cost(CARDS.fetch(x))
        mine.delete(:staff_discounts) if ability_card?(x)
        mine.delete(:cuffs_discount) if ability_card?(x)
        cost += CARDS[printed_name(find(y))]['cost'] if x=='Mind Control'
        if y=='destroy resources' && CARDS[x]['resource_payment']
          select_exact(seat,x,resource_ids(seat),CARDS[x]['resource_payment']) { |ids| ids.each { |key| destroy_resource(key) } }
          y=nil
          cost=0
        elsif y=='remove allies' && CARDS[x]['grave_payment']
          select_grave_cost(seat,CARDS[x]['grave_payment'],'ally')
          y=nil
          cost=0
        elsif x=='Freezing Trap'
          target,method=y.split('~')
          if method=='exhaust hero'
            mine[:hero][:ready]=false
            cost=0
          end
          y=target
        elsif x=='Silencing Shot' && funds(seat)<play_cost(CARDS[x])
          ranged=mine[:weapons].find { |w| CARDS[w[:name]]['slot']=='Ranged' && w[:ready] }
          ranged[:ready]=false if ranged
          cost=0
        elsif ['Immolation Trap','Frost Trap'].include?(x)
          target,method=x=='Frost Trap' ? [nil,y] : y.split('~')
          if method=='exhaust hero'
            mine[:hero][:ready]=false
            cost=0
          end
          y=target
        elsif x=='Shadowburn'
          y,resource=y.split('~')
          burn_resource=resource
        elsif ['Blood Fury','Lightning Storm'].include?(x)
          cost+=y.to_i
        end
        y,cost = pay_talent_cost(seat,x,y,cost)
        cost += y.split(':').last.to_i if ['Aimed Shot','Arcane Missiles'].include?(x)
        mine[:spent] += [0,cost-(mine.delete(:card_discount)||0)].max
        destroy_resource(burn_resource) if burn_resource
        mine[:hero][:damage] += 2 if ['Life Tap','Bloodrage'].include?(x)
      end
      unless op=='keep equipment'
        link=[op, seat, x, y, "L#{@revision}"]
        link[5]=source_key if op=='use ally'
        @chain << link
        if op=='play' && ['Lightning Storm','Slice and Dice','Explosions!',"Dragon's Breath"].include?(x)
          n=x=='Explosions!' ? 2 : (x=="Dragon's Breath" ? 3 : y.to_i)
          targets = (x=="Dragon's Breath" || x=='Explosions!') ? y.split(':') : spell_targets({'target'=>x=='Slice and Dice' ? 'character' : 'ally'},seat)
          if x=='Slice and Dice'
            g=mine[:grave]
            ids=g.select { |c| grave_combo?(seat,c) }.map { |c| g.key(c) }
            select_exact(seat,x,ids,n) { |keys| keys.each { |k| g.exile(k) }; allocate_damage(link,seat,n,targets) }
          else
            allocate_damage(link,seat,n,targets)
          end
        end
        record_play(seat,x) if op=='play'
        @log << "P#{seat+1}: #{public_link(link)}"
      end
      if op=='play' && ability_card?(x)
        queue_form_loss(seat) unless CARDS[x]['feral']
        portal_attachments(seat,'Moonkin Form').each { |a| battle_trigger(seat,'expire attachment',a[:id]) } unless CARDS[x]['ability_tag'].to_s.start_with?('Balance')
      end
    end
    exhaust_watches.each { |a,unit| battle_trigger(a[:owner],a[:name],unit[:id]) unless unit[:ready] }
    ready_graysons.each do |owner,c|
      battle_trigger(owner,c[:name],targets:characters.map { |obj| obj[:id] }) unless c[:ready]
    end
    if hands_before
      @attachments.select { |a| a[:name]=='Evocation' }.each do |a|
        hand=mine(a[:owner])[:hand].tally
        battle_trigger(a[:owner],'expire attachment',a[:id]) if hands_before[a[:owner]].any? { |n,v| hand.fetch(n,0)<v }
      end
    end
    continue_revivals
    check_damage
    flush_pending_draws
    announce_battle_triggers
    @log.shift while @log.size > 40
  end

  def record_play(seat,name)
    p=mine(seat)
    p.delete(:jar_discount) if CARDS[name]['pet']
    if ability_card?(name) && !CARDS[name]['ability_tag'].to_s.start_with?('Restoration')
      portal_attachments(seat,'Tree of Life').each { |a| battle_trigger(seat,'expire attachment',a[:id]) }
    end
    p[:last_card_turn]=@turn
    p.delete(:instant_ally_turn) if CARDS[name]['type']=='ally'
    if ability_card?(name)
      portal_attachments(seat,'Flight Form').each { |a| battle_trigger(seat,'expire attachment',a[:id]) }
      if CARDS[name]['ability_tag'].to_s.start_with?('Shadow') || Array(CARDS[name]['search_tags']).include?('Shadow')
        portal_attachments(seat,'Vampiric Touch').each { battle_trigger(seat,'Vampiric Touch') }
      end
      p[:allies].count { |a| a[:name]=='Celee Cogfreeze' }.times { battle_trigger(seat,'Celee Cogfreeze') }
    end
    if ability_card?(name)
      portal_attachments(seat,'Arcane Power').each { battle_trigger(seat,'Arcane Power',@chain.last[4]) }
    end
    @attachments.select { |a| a[:owner]==seat && a[:name]=='Mind Vision' }.each { |a| battle_trigger(seat,'Mind Vision',a[:id]) }
    if ability_card?(name)
      if p[:ability_turn]!=@turn && @active==seat
        p[:allies].count { |a| a[:name]=='Naolin Sunsurge' }.times { battle_trigger(seat,'Naolin draw') }
      end
      p[:ability_turn]=@turn
      (p.delete(:inner_focus)||0).times { battle_trigger(seat,'Inner Focus',CARDS[name]['cost']) }
      mine(seat)[:armor].count { |e| e[:name]=='Crimson Felt Hat' }.times { battle_trigger(seat,'Crimson Felt Hat',targets:spell_targets({'target'=>'armor'},seat)) }
      if Array(CARDS[name]['classes']).include?('Hunter')
        mine(seat)[:weapons].count { |e| e[:name]=="Lok'delar, Stave of the Ancient Keepers" }.times { battle_trigger(seat,"Lok'delar, Stave of the Ancient Keepers") }
      end
      mine(seat)[:weapons].count { |w| w[:name]=='Headmaster’s Charge' }.times { battle_trigger(seat,'Headmaster’s Charge') }
    end
    if CARDS[name]['ability_tag']=='Holy'
      @attachments.count { |a| a[:owner]==seat && a[:name]=='Spiritual Healing' }.times do
        battle_trigger(seat,'Spiritual Healing',targets:characters.map { |c| c[:id] })
      end
    end
    @attachments.select { |a| a[:owner]==seat && (a[:name]=='Mind Control' || (a[:name]=='Shadowform' && CARDS[name]['ability_tag']=='Holy')) }.each do |a|
      battle_trigger(seat,'expire attachment',a[:id])
    end
    @plays << {revision:@revision,seat:seat,name:name}
    @plays.shift if @plays.size>48
  end

  def remove_from_hand(name)
    mine[:hand].delete_at(mine[:hand].index(name))
  end

  def window(phase)
    @phase = phase
    @actor = @active
  end

  def start_turn
    @players.each { |pl| pl.delete(:readiness_turn) if pl[:readiness_turn] && pl[:readiness_turn]<@turn }
    @forbidden_names=[]
    @players.each { |pl| pl.delete(:arcane_links) }
    @players.each do |pl|
      pl.delete(:mana_shield)
      pl[:allies].each { |a| a.delete(:copied_powers) }
      pl.delete(:jar_discount)
      pl.delete(:recombobulation)
      pl.delete(:quest_reduction)
      pl.delete(:inner_focus)
      pl[:weapons].each { |w| w.delete(:girdle) }
    end
    locked=mine(1-@active)[:allies].any? { |a| a[:name]=='Ivus the Forest Lord' }
    @attachments.each { |a| a[:ready]=true if a[:owner]==@active && !locked }
    @turn += 1
    synchronize_controls
    @placed = false
    mine(@active)[:spent] = 0
    equipment(mine(@active)).each { |w| w[:ready] = true } unless locked
    field(@active).each do |c|
      c[:can_activate] = true
      skip = c.delete(:skip_ready)
      rooted = @attachments.any? { |a| a[:host] == c[:id] && ['Entangling Roots','Hamstring'].include?(a[:name]) }
      earthbound = c!=mine(@active)[:hero] && mine(1-@active)[:allies].any? { |a| a[:name]=='Earthbind Totem' }
      if c[:name]=='Helwen' && !c[:ready] && !skip && !rooted && !earthbound
        (@helwen_ready ||= []) << c[:id]
      else
        c[:ready] = true unless skip || rooted || earthbound || c[:name]=='Borlis Brode' || (locked && c!=mine(@active)[:hero])
      end
    end
    window(:ready)
    @helwen_ready&.any? ? choose_helwen_ready : collect_triggers(:ready)
    @log << "Turn #{@turn}, P#{@active+1}."
  end

  def strike_window(step)
    if step==:defend && @combat && @combat.last==mine(1-@active)[:hero][:id] && mine(@active)[:allies].include?(find(@combat.first))
      portal_attachments(1-@active,'Soulshatter').each { battle_trigger(1-@active,'Soulshatter') }
    end
    if step==:defend && @combat
      @combat.each do |id|
        ally=find(id)
        foe=find((@combat-[id]).first)
        if ally && foe && ally[:name]=='High Overlord Saurfang' && @players.any? { |pl| pl[:allies].include?(foe) }
          owner=@players.index { |pl| pl[:allies].include?(ally) }
          battle_trigger(owner,ally[:name],foe[:id])
        end
      end
    end
    seat = step == :attack ? @active : 1-@active
    id = step == :attack ? @combat.first : @combat.last
    p = mine(seat)
    if !(seat != @active && mine(@active)[:allies].any? { |c| c[:name] == 'Grint Sundershot' }) && id == p[:hero][:id] && !strike_options(seat).empty?
      @phase = step == :attack ? :strike_attack : :strike_defend
      @actor = seat
    else
      window(step)
      collect_triggers(step)
    end
  end

  def finish_turn
    characters.each { |c| c[:atk] -= c.delete(:turn_bonus) || 0 }
    @players.each { |p| p[:hero].delete(:warrax_bonus) }
    characters.each do |c|
      c[:hp] -= c.delete(:turn_health) || 0
      c.delete(:attacking_hero_bonus)
      c.delete(:attacking_ally_bonus)
      c.delete(:attacking_bonus)
      c.delete(:prevent_damage)
      c.delete(:stealth_guard)
      c.delete(:defense_attack)
      c.delete(:shield)
      c.delete(:frozen)
      c.delete(:no_protection)
      c[:keys] -= c.delete(:temporary_keys) || []
    end
    @players.each do |p|
      p.delete(:monkey_uses)
      p.delete(:staff_discounts)
      p.delete(:illumination_discount)
      p[:weapons].each { |w| w.delete(:stellaris_discount) }
      p.delete(:ally_hit_hero)
      p.delete(:card_discount)
      p.delete(:ranged_bonus)
      p.delete(:horde_attack)
      p.delete(:pack_attack)
      p[:weapons].each { |w| w.delete(:growth) }
    end
    @players.each { |p| p.delete(:strike_discount); p.delete(:weapon_boost) }
    @rallies.fill(0)
    @cry_seat = nil
    loop do
      @active = @extra_turns&.pop || 1-@active
      break unless mine(@active).fetch(:skip_turns,0).positive?
      mine(@active)[:skip_turns]-=1
    end
    start_turn
  end

  def advance
    case @phase
    when :ready
      return window(:action) if @turn == 1
      draw_one(@active)
      characters.each do |unit|
      unit.delete(:no_powers) if unit[:no_powers] && unit[:no_powers]!=@turn
    end
    return if @result
      window(:draw)
    when :draw then window(:action)
    when :action
      window(:end)
      collect_triggers(:end)
    when :end then mine[:hand].size > hand_limit(@actor) ? window(:discard) : finish_turn
    when :attack
      return end_combat unless @combat.all? { |id| find(id) }
      if protectors.empty?
        strike_window(:defend)
      else
        @phase = :protect
        @actor = field(@active).include?(find(@combat.last)) ? @active : 1-@active
      end
    when :defend
      a, d = @combat.map { |id| find(id) }
      if a && d
        @log << "#{a[:name]} fought #{d[:name]}."
        retaliation = (a[:keys].include?('Long-Range') || a[:bow_range]) ? 0 : d[:atk]
        defender_seat=field(@active).include?(d) ? @active : 1-@active
        return damage([[d, combat_amount(@active,a,a[:atk])], [a, combat_amount(defender_seat,d,retaliation)]], combat: true)
      end
      end_combat
    end
  end

  def damage(packets, combat_spell: false, combat: false, freeze_targets: false, source_seat: nil, hero_source: false, bypass: false, &after_damage)
    @spell_combat=combat_spell
    @damage_source = [source_seat,hero_source]
    @bypass_shield = []
    @after_damage = after_damage
    @freeze_targets = freeze_targets
    @packets = packets.map do |c,n|
      if n>0 && c[:intervene]&.last==@turn
        c=mine(c.delete(:intervene).first)[:hero]
      end
      blessing=@attachments.find { |a| a[:host]==c[:id] && a[:name]=='Blessing of Sacrifice' }
      [blessing ? mine(blessing[:owner])[:hero] : c,[n,0].max]
    end
    @combat_damage = combat
    @resume_phase = @phase
    @shield_decisions = [@active, 1-@active].select do |seat|
      p = mine(seat)
      unpreventable = bypass
      if combat
        source = mine(1-seat)
        unpreventable ||= source[:allies].any? { |a| a[:name]=='Kelvor Valorshine' && @combat.include?(a[:id]) }
        hero_in_combat = @combat.include?(source[:hero][:id])
        unpreventable ||= hero_in_combat && portal_attachments(1-seat,'Surprise Attacks').any?
        unpreventable ||= hero_in_combat && (source[:armor].any? { |a| a[:name]=='Lionheart Helm' } || @striking&.dig(1-seat,:name)=='Annihilator')
      elsif hero_source
        unpreventable ||= mine(source_seat)[:armor].any? { |a| a[:name]=='Lionheart Helm' }
      end
      @packets.each do |packet|
        target,n=packet
        next unless n.positive? && field(seat).include?(target)
        attacker = combat ? find((@combat-[target[:id]]).first) : (mine(source_seat)[:hero] if hero_source)
        packet[1]=modified_packet(attacker,target,n,seat,unpreventable)
      end
      if unpreventable
        @packets.each { |c,_| @bypass_shield << c[:id] if field(seat).include?(c) }
      end
      !unpreventable && p[:armor].any? { |e| e[:ready] } &&
        @packets.any? { |c, amount| c.equal?(p[:hero]) && amount.positive? }
    end
    continue_damage
  end

  def continue_damage
    if (seat = @shield_decisions.shift)
      @phase = :prevent
      @actor = seat
    else
      @packets.each do |packet|
        c, amount = packet
        if !@bypass_shield.include?(c[:id]) && (c[:prevent_damage] || ((@combat_damage || @spell_combat) && c[:stealth_guard] && c[:keys].include?('Stealth')))
          packet[1] = amount = 0
        end
        if c[:combat_shield] && !@bypass_shield.include?(c[:id])
          absorbed = [amount,c[:combat_shield]].min
          c[:combat_shield] -= absorbed
          amount = packet[1] -= absorbed
        end
        if c[:shield] && !@bypass_shield.include?(c[:id])
          absorbed = [amount,c[:shield]].min
          c[:shield] -= absorbed
          amount = packet[1] -= absorbed
        end
        c[:previous_damage] = c[:damage]
        c[:damaged_turn] = @turn if amount.positive?
        c[:damage] += amount
        c[:frozen] = true if @freeze_targets && amount.positive?
      end
      @packets.each { |c,n| damage_event(c,n) }
      @combat_damage ? end_combat : window(@resume_phase)
      packets, @packets = @packets, nil
      callback, @after_damage = @after_damage, nil
      @spell_combat=false
      callback.call(packets) if callback
    end
  end

  def destroy_equipment(id)
    @players.each_with_index do |p, seat|
      %i[weapons armor items].each do |zone|
        item = p[zone].find { |e| e[:id] == id }
        next unless item
        return if zone==:weapons && p[:protected_weapons_turn]==@turn
        if zone == :weapons && @combat && @striking[seat].equal?(item)
          @strike_weapons&.dig(seat)&.delete(item)
          p[:hero][:atk] -= @strike_bonus.delete(seat).to_i
          @striking[seat]=@strike_weapons&.dig(seat)&.last
          if @striking[seat]
            @strike_bonus[seat]=weapon_attack(p,@striking[seat])
            p[:hero][:atk]+=@strike_bonus[seat]
          end
        end
        p[zone].delete(item)
        mine(item.fetch(:previous_controller,seat))[:grave] << item[:name]
        return
      end
    end
  end

  def end_combat
    @strike_weapons={}
    @players.each { |pl| pl[:hero][:atk]-=pl[:hero].delete(:berserk_combat).to_i }
    @strike_bonus.each { |seat, n| mine(seat)[:hero][:atk] -= n }
    @players.each { |p| p[:hero].delete(:bow_range) }
    @players.each { |p| p[:hero].delete(:combat_shield) }
    @protecting_id = nil
    @combat = nil
    window(:action)
  end

  def resolve(link)
    op, seat, x, y = link
    p = mine(seat)
    case op

    when 'ongoing trigger' then resolve_ongoing_trigger(seat,x,y)
    when 'invoke' then resolve_additional_power(seat,x,y)
    when 'fang restriction' then mine(x)[:fang_turn]=@turn
    when 'watcher damage' then ally_damage(seat,[[find(x),1]]) if find(x)
    when 'flame wrath' then hero_damage(seat,field(1-seat).map { |c| [c,1] })
    when 'truesilver shield' then p[:hero][:combat_shield] = p[:hero].fetch(:combat_shield,0)+3 if @combat
    when 'leeroy entry'
      p[:allies].reject { |a| a[:id]==x }.each { |a| a[:ready]=false; a[:skip_ready]=true }
    when 'cash agate' then 2.times { resolve(['draw trigger',seat,'Mana Agate',nil]) unless @result }
    when 'break stealth','destroy damaged ally','combat discard','skip ready','strength counter','ready thrash'
      resolve_damage_trigger(op,seat,x)
    when 'offer reclaim'
      if funds(seat)>=2
        @reclaim_key,@reclaim_resume = x,@phase
        @phase,@actor = :reclaim,seat
      end
    when 'delayed return'
      card = p[:grave].take(x)
      p[:hand] << card if card
    when 'expire peasant','return Tooga'
      token = p[:allies].find { |a| a[:id]==x }
      if token
        p[:allies].delete(token)
        2.times { draw_one(seat) unless @result } if op=='return Tooga'
      end
    when 'ranged strike' then p[:hero][:bow_range] = true if @combat
    when 'gumbo return'
      card=p[:grave].take(x)
      p[:deck] << card if card
    when 'lose form' then forms(seat).reject { |a| ['Travel Form','Moonkin Form','Flight Form'].include?(a[:name]) }.each { |a| remove_attachment(a) }
    when 'armor trigger'
      case x
      when 'Argent Crusader' then [seat,1-seat].each { |i| draw_one(i) }
      when 'Lei of Lilies' then heal(p[:hero],1) if p[:hand].size>=4
      when 'Bad Mojo Mask' then choose_discards(@active,1)
      when 'Truesilver Breastplate' then heal(p[:hero],1)
      when 'Skullflame Shield' then hero_damage(seat,field(1-seat).map { |c| [c,1] })
      end
    when 'keep equipment' then return
    when 'charm'
      control_ally(find(y),seat,:charm,x) if find(x)&.dig(:ready)==false && find(y)
    when 'consume resources'
      item=equipment(p).find { |e| e[:id]==x }
      if item && item[:name]=='Invulnerable Mail'
        item[:ready]=true
      elsif item
        item[:discount_turn]=@turn
        item[:twig_discount]=item.fetch(:twig_discount,0)+3
      end
    when 'unleash souls' then resurrect_all
    when 'consume allies' then destroy_ally(find(y)) if find(y)
    when 'link soul' then p[:hero][:shield]=p[:hero].fetch(:shield,0)+1
    when 'gamble' then landro_flip(seat)
    when 'purify grave'
      owner,key=y.split(':',2)
      card=mine(owner.to_i)[:grave].exile(key)
      heal(find(x),1) if card && find(x)
    when 'smash'
      victim=find(y)
      destroy_ally(victim) if victim && !@players.any? { |pl| pl[:hero].equal?(victim) }
    when 'battle trigger' then resolve_battle_trigger(seat,x,y)
    when 'add bone'
      armor = p[:armor].find { |e| e[:id]==x }
      armor[:bones] = armor.fetch(:bones,0)+1 if armor
    when 'use equipment' then resolve_equipment(seat,x,y)
    when 'use ally' then resolve_ally_power(seat,x,y)
    when 'hero power' then resolve_hero(seat,x,y)
    when 'ally trigger' then resolve_trigger(seat,x,y)
    when 'sacred duty heal' then heal(p[:hero],1)
    when 'periodic heal' then heal(find(y),1) if find(y)
    when 'start heal' then heal(find(y),CARDS.fetch(x).fetch('start_heal')) if find(y)
    when 'periodic damage'
      target = find(y)
      return if x=='Moonfire' && !@attachments.any? { |a| a[:id]==link[6] }
      hero_damage(seat,[[target,CARDS[x]['tick']]],bypass:CARDS[x]['unpreventable']) if target && (x!='Rake' || forms(seat).any? { |a| CARDS[a[:name]]['form']=='Cat' })
    when 'Warrax flip'
      p[:hero][:warrax_bonus] = true
      p[:hero][:keys] |= ['Protector']
    when 'Ta’zo flip'
      target = find(x)
      hero_damage(seat,[[target,3]]) if target
    when 'Blaine flip'
      destroy_equipment(x)
    when 'Abbie trigger'
      [[x, 1], [y, -1]].each do |id, bonus|
        target = find(id)
        next unless target
        target[:atk] += bonus
        target[:turn_bonus] = target.fetch(:turn_bonus, 0) + bonus
      end
    when 'draw trigger'
      draw_one(seat)
    when 'complete'
      begin_reward(seat,x,y)
      if CARDS[x]['quest_target']
        recovered = p[:grave].take(y)
        p[:hand] << recovered if recovered
      end
      if CARDS[x]['quest_effect'] == 'recycle'
        p[:deck] = (p[:deck]+p[:grave]).shuffle(random:@rng)
        p[:grave].clear
      end
      if CARDS[x]['discard_hand']
        p[:hand].each { |name| p[:grave] << name }
        p[:hand].clear
      end
      CARDS[x]['draw'].times { draw_one(seat) unless @result }
      choose_discards(seat,CARDS[x]['discard_after_draw']) if CARDS[x]['discard_after_draw'] && !@result
      if CARDS[x]['quest_effect']=='discard' && !p[:hand].empty? && !@result
        @quest_resume = @phase
        @phase = :quest_discard
        @actor = seat
      end
    when 'battle cry', 'strength'
      @cry_seat = seat if op == 'battle cry'
      recipients = op == 'strength' ? [p[:hero]] : p[:allies]
      bonus = op == 'strength' ? 3 : 1
      recipients.each do |c|
        c[:atk] += bonus
        c[:turn_bonus] = c.fetch(:turn_bonus, 0) + bonus
      end
    when 'attack'
      portal_attachments(seat,'Berserking').each { |a| battle_trigger(seat,'Berserking',a[:id]) } if x==p[:hero][:id]
      return unless attack_allowed?(find(x),find(y))
      @combat = [x, y]
      battle_trigger(seat,'Abacus of Violent Odds') if x==mine(seat)[:hero][:id] && mine(seat)[:items].any? { |item| item[:name]=='Abacus of Violent Odds' }
      find(x)[:ready] = false
      if x==p[:hero][:id]
        portal_attachments(seat,'Flight Form').each { |a| battle_trigger(seat,'expire attachment',a[:id]) }
        portal_attachments(seat,'Call of the Wild').each { battle_trigger(seat,'Call of the Wild',targets:[mine(1-seat)[:hero][:id]]) }
      end
      attacker = find(x)
      if attacker[:name]=='Windseer Tarus' && attacker[:attacked_turn]!=@turn
        @chain << ['ongoing trigger',seat,'Windseer Tarus',x]
      end
      case attacker[:name]
      when 'Chops' then battle_trigger(seat,'Chops',targets:characters.map { |c| c[:id] })
      when 'Voss Treebender' then battle_trigger(seat,attacker[:name],targets:characters.map { |c| c[:id] })
      when 'Gartok Skullsplitter' then battle_trigger(seat,attacker[:name],targets:@players.flat_map { |pl| pl[:armor].map { |e| e[:id] } })
      end
      if attacker[:attacked_turn]!=@turn
        p[:allies].count { |a| a[:name]=='Windfury Totem' }.times { battle_trigger(seat,'Windfury Totem',x) }
      end
      attacker[:attacked_turn]=@turn
      attacker[:attacked_hero_turn]=@turn if y==mine(1-seat)[:hero][:id]
      @strike_bonus,@striking,@strike_weapons = {},{},{}
      strike_window(:attack)
    when 'play'
      card = CARDS.fetch(x)
      return resolve_set_spell(card, seat, x, y) if card['target']
      if %w[weapon armor item].include?(card['type'])
        zone = {'weapon'=>:weapons,'armor'=>:armor,'item'=>:items}.fetch(card['type'])
        @serial += 1
        p[zone] << {id: "E#{@serial}", name: x, ready: !card['enters_exhausted']}
        if ['Belt of the Archmage','Herod’s Shoulder','Whitemane’s Chapeau'].include?(x)
          @chain << ['ongoing trigger',seat,x,nil]
        end
        battle_trigger(seat,x,targets:spell_targets({'target'=>'damaged ally'},seat)) if x=='Halberd of Smiting'
        battle_trigger(seat,x,targets:characters.map { |c| c[:id] }) if x=='Will of Arlokk'
        if x=='Touch of Chaos'
          source=p[zone].last
          source[:removed]=p[:grave].select { |n| ability_card?(n) }.map { |n| p[:grave].take(p[:grave].key(n)) }
          (p[:touch_exile] ||= []) << source[:removed]
        end
        battle_trigger(seat,x,targets:outland_targets(x,seat)) if ['Predatory Gloves','Sun-Gilded Shouldercaps'].include?(x)
        battle_trigger(seat,x) if x=='The Lobotomizer'
        conflicts = equipment_conflict(p)
        if conflicts.size > 1
          @conflict,@conflict_resume = conflicts,@phase
          @phase,@actor = :uniqueness,seat
        end
      elsif card['type'] == 'ally'
        @serial += 1
        bonus = @cry_seat == seat ? 1 : 0
        p[:allies] << {owner:seat,turn_bonus: bonus, id: "A#{@serial}", name: x, atk: card['attack'] + bonus, hp: card['health'],
                       damage: 0, born: @turn, ready: true, keys: card['keywords'].dup}
        entering = p[:allies].last
        entering[:damage] = card['entry_damage'] if card['entry_damage']
        entering[:divine_shield] = true if x=='Miandra'
        battle_trigger(seat,x,targets:outland_targets(x,seat)) if card['outland_entry']
        if card['cost'] <= 5
          @players.each_with_index do |player, owner|
            player[:allies].count { |a| a[:name]=='"He Who Has No Life"' }.times { battle_trigger(owner,'"He Who Has No Life"',entering[:id]) }
          end
        end
        if x=='Doomguard'
          battle_trigger(seat,x,entering[:id])
        elsif x=="Nyn'jah"
          battle_trigger(seat,x,entering[:id],targets:equipment(mine(1-seat)).select { |e| equipment_targetable?(e,seat) }.map { |e| e[:id] })
        end
        mine(1-seat)[:allies].count { |a| a[:name]=='Stone Guard Rashun' }.times { battle_trigger(1-seat,'Stone Guard Rashun',entering[:id]) }
        battle_trigger(seat,x,entering[:id]) if x=='Barak the Shamed'
        mine(1-seat)[:allies].count { |a| a[:name]=='Watcher Mal’wi' }.times { @chain << ['watcher damage',1-seat,entering[:id],nil] }
        @chain << ['leeroy entry',seat,entering[:id],nil] if x=='Leeroy Jenkins'
        if card['pet'] || card['unique'] || card['totem']
          pets = p[:allies].select do |a|
            other = CARDS[a[:name]]
            card['pet'] ? other['pet'] : (card['totem'] ? other['totem']==card['totem'] : a[:name]==x)
          end
          pets=portal_conflict(p) if card['pet']
          if pets.size>1
            @conflict,@conflict_resume = pets,@phase
            @phase,@actor = :uniqueness,seat
          end
        end
        if card['trigger'] == 'enter'
          if targeted_entry?(x)
            unless entry_targets(x,seat).empty?
              @entry_name = x
              @phase = :entry_target
              @actor = seat
            end
          else
            @chain << ['ally trigger',seat,x,p[:allies].last[:id]]
          end
        end
        case card['enters']
        when 'shift'
          @phase = :trigger_targets
          @actor = seat
        when 'draw'
          @chain << ['draw trigger', seat, x, nil]
          @log << public_link(@chain.last)
        end
      else
        target = find(y)
        case card['effect']
        when 'destroy equipment'
          item=@players.flat_map { |pl| equipment(pl) }.find { |e| e[:id]==y }
          destroy_equipment(y) if item && equipment_targetable?(item,seat)
        when 'area damage' then hero_damage(seat,field(1-seat).map { |c| [c,3] })
        when 'exhaust ally' then target[:ready] = false if target
        when 'return ally', 'destroy ally'
          owner = @players.find { |pl| pl[:allies].include?(target) }
          if owner
            if card['effect']=='return ally'
              owner[:allies].delete(target)
              mine(target.fetch(:owner,@players.index(owner)))[:hand] << printed_name(target)
            else
              destroy_ally(target)
            end
          end
        when 'reduce attack'
          if target
            target[:atk] -= 2
            target[:turn_bonus] = target.fetch(:turn_bonus,0) - 2
          end
        else
          hero_damage(seat,[[target, card['damage']]]) if eligible?(x, target)
        end
        p[:grave] << x
      end
    end
  end

  def check_damage
    synchronize_controls
    restore_borrowed_equipment
    check_hogger_departures
    @players.each_with_index do |p, i|
      loop do
        refresh_army(p)
        before = p[:allies].size
        p[:allies].select { |c| c[:damage]>=c[:hp] && c[:indestructible]!=@turn }.each { |ally| destroy_ally(ally) }
        break if before == p[:allies].size
      end
      p[:hand].reject! { |name| CARDS.dig(name,'token') }
      p[:grave].reject! { |name| CARDS.dig(name,'token') }
      @result = "Player #{2-i} wins by hero damage."  if p[:hero][:damage] >= p[:hero][:hp] && !portal_immortal?(i,p[:hero]) && p[:allies].none? { |c| c[:name]=='Valthak Spiritdrinker' }
    end
    if [:ready,:draw,:action,:attack,:defend,:end].include?(@phase)
      @players.each_with_index do |pl,i|
        conflicts=portal_conflict(pl)
        next unless conflicts.size>1
        @conflict,@conflict_resume=conflicts,@phase
        @phase,@actor=:uniqueness,i
        break
      end
    end
    @attachments.select { |a| a[:host] && !find(a[:host]) && !@players.any? { |player| equipment(player).any? { |e| e[:id]==a[:host] } } }.each { |a| remove_attachment(a) }
  end

  def public_link(link)
    op, seat, x, y = link
    return 'place face-down resource' if op == 'resource'
    x=x.split('~').first if ['invoke','use equipment'].include?(op)
    [op,x,y].compact.join(' ').gsub(/\b(?:[AHEP]\d+|L\d+|R[12]-\d+)\b/) do |key|
      if key=='P1' || key=='P2'
        mine(key[1].to_i-1)[:hero][:name]
      else
        portal_permanent(key)&.dig(:name) || (key.start_with?('R') ? 'resource' : 'card')
      end
    end
  end

  def chain_view(link)
    op,seat,x,y,id,origin=link
    source=link[6] || origin
    name=x
    case op
    when 'use equipment','invoke'
      name,source=x.split('~')
    when 'hero power','Warrax flip','Ta’zo flip','Blaine flip','battle cry','strength'
      source=mine(seat)[:hero][:id]
      name=mine(seat)[:hero][:name]
      y=x if op.end_with?(' flip')
    else
      if x.is_a?(String) && x.match?(/\A[AHEP]\d+\z/)
        source ||= x
        name=(find(x) || equipment(mine(seat)).find { |e| e[:id]==x } || {})[:name]
      end
    end
    if !source && op.end_with?('trigger')
      candidates=(field(seat)+equipment(mine(seat))+@attachments.select { |a| a[:owner]==seat }).select { |a| a[:name]==name }
      source=candidates.first[:id] if candidates.length==1
    end
    target_values=op=='Abbie trigger' ? [x,y] : [y]
    targets=target_values.flatten.flat_map { |value| value.to_s.split(/[:~=]/) }.grep(/\A[AHEPL]\d+\z/)
    targets.reject! { |target| target==source && op.end_with?('trigger') && op!='Abbie trigger' }
    if op=='Abbie trigger'
      name='Abbie Whizzleblade'
      source=mine(seat)[:allies].reverse.find { |ally| ally[:name]==name }&.dig(:id)
    end
    {id:id,label:public_link(link),owner:seat,source:source,name:name,targets:targets}
  end

  def exile_ally(ally)
    return unless ally
    controller=@players.index { |p| p[:allies].include?(ally) }
    return unless controller
    mine(controller)[:allies].delete(ally)
    name=printed_name(ally)
    return if CARDS[name]['token']
    owner=ally.fetch(:owner,controller)
    entry=String.new(name)
    mine(owner)[:grave].exiled << entry
    [owner,entry]
  end

  def exiled_cards(seat)
    suspended=Array(@suspended_hands).select { |hand| hand[:seat]==seat }.flat_map { |hand| hand[:cards] }
    linked=Array(mine(seat)[:touch_exile]).flatten
    mine(seat)[:grave].exiled + suspended + linked
  end

  def view(seat)
    {turn: @turn, active: @active, actor: @actor, phase: @phase, revision: @revision, result: @result,
     hand: mine(seat)[:hand], resources: mine(seat)[:resources], chain: @chain.map { |l| public_link(l) },
     entry_name: ([:entry_target,:optional_entry].include?(@phase) ? @entry_name : nil), entry_target: (@phase == :optional_entry ? @entry_target : nil),
     plays: @plays.last(48), attachments: @attachments, resource_labels: public_resource_labels(seat), links: @chain.map { |l| chain_view(l) },
     choice_prompt: (@card_choice[:prompt] if @phase==:card_choice && seat==@actor),
     quest_reward: (@reward[:name] if [:quest_choice,:quest_bottom].include?(@phase) && seat==@actor),
     combat: @combat, pending_damage: @phase == :prevent ? @packets.map { |c,n| [c[:id],n] } : nil, log: @log.last(6), moves: seat == @actor ? legal : [],
     players: @players.each_with_index.map { |p,i| {field: field(i).map { |c| c[:printed_name] ? c.merge(name:c[:printed_name],sheep:true) : c }, revealed_hand: (@attachments.any? { |a| a[:owner]!=i && a[:name]=='Mind Vision' } ? p[:hand].dup : nil), hand: p[:hand].size, top_card: (p[:deck].last if p[:face_up_deck]), deck: p[:deck].size,
       quests: p[:quests], items:p[:items], armor: p[:armor], weapons: p[:weapons], power: p[:power],
       resources: p[:resources].size, available: funds(i), grave: p[:grave],
       exiled: exiled_cards(i)} }}
  end
end
