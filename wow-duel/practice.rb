# Repeatable starting positions for solo browser playtests.
class PracticeDuel < Duel
  def initialize(card, preferred_hero)
    raise ArgumentError, 'Choose a supported card' unless CARDS[card] && !CARDS[card]['token']
    hero=([preferred_hero]+HEROES).find { |h| HEROES.include?(h) && !Duel.card_restriction(h,card) }
    raise ArgumentError, 'No compatible hero for this card' unless hero
    deck=Duel.deck(File.join(__dir__,'warrax.json'))
    support=CARDS.keys.select { |n| !Duel.card_restriction(hero,n) && n!=card }
    super([support.cycle.take(60),deck],heroes:[hero,'Warrax'],rng:Random.new(42))
    act(actor,actor.zero? ? 'first' : 'second')
    2.times { act(actor,'keep') }
    2.times { act(actor,'pass') }
    mine(0)[:hand].replace([card,'Krol Blade','Your Fortune Awaits You'])
    mine(1)[:hand].clear
    2.times do |seat|
      p=mine(seat)
      p[:resources].concat(['Cerwyn']*[12,CARDS[card]['cost'].to_i+5].max)
      resolve(['play',seat,'Brigg',nil])
      resolve(['play',seat,'Krol Blade',nil])
      resolve(['play',seat,'Golem Skull Helm',nil])
      resolve(['play',seat,'Power Word: Fortitude',p[:allies].first[:id]])
      p[:quests] << 'Your Fortune Awaits You'
      p[:hero][:damage]=2
      p[:allies].first[:damage]=1
      p[:grave] << 'Brigg'
      refresh_army(p)
    end
    foe=mine(1)[:allies].first
    if CARDS[card]['requires_stealth']
      mine(0)[:hero][:temporary_keys]=['Stealth']
      refresh_army(mine(0))
    end
    @strike_bonus,@striking,@strike_weapons={},{},{}
    case CARDS[card]['target']
    when 'ally fighting hero'
      @combat=[foe[:id],'H1']
      @active=1
      @phase=:attack
    when 'attacker'
      @combat=[foe[:id],'H1']
      @phase=:attack
    when 'attacking ally','attacker of hero','trap attacker','hero threat'
      @active=1
      @combat=[foe[:id],'H1']
      @phase=:attack
    when 'protecting ally'
      @combat=[mine(0)[:hero][:id],foe[:id]]
      @protecting_id=foe[:id]
      @phase=:defend
    when 'large ally' then resolve(['play',1,'Lynda Steele',nil])
    when 'missed attacker' then foe[:attacked_hero_turn]=@turn
    when 'exhausted character' then foe[:ready]=false
    when 'wounded hero' then mine(1)[:hero][:hero_combat_hit]={0=>@turn}
    end
    case card
    when 'Kill Command' then resolve(['play',0,'Bloodclaw',nil])
    when 'Victory Rush' then mine(0)[:fatal_combat_turn]=@turn
    when 'Righteous Defense'
      @combat=[foe[:id],mine(0)[:allies].first[:id]]
      @active=1
      @phase=:attack
    when 'Fizzle'
      @chain << ['play',1,'Wrath','H1',"L#{@revision}"]
    when 'Counterspell'
      @chain << ['play',1,'Fireball','H1',"L#{@revision}"]
    when 'On Your Feet'
      @active=1
      mine(0)[:allies].first[:ready]=false
    when 'Bestial Wrath','Dark Pact'
      resolve(['play',0,card=='Dark Pact' ? 'Grimdron' : 'Bloodclaw',nil])
    when 'Deadly Poison','Crippling Poison','Anesthetic Poison'
      mine(1)[:hero][:hero_combat_hit]={0=>@turn}
    when 'Coup de Grâce','Backstab'
      mine(1)[:allies].first[:ready]=false
    when 'Searing Totem'
      resolve(['play',0,card,nil])
      start_turn
    end
    @log << "Practice: #{card}."
  end
end
