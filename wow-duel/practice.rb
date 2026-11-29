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
    case card
    when 'Counterspell'
      @chain << ['play',1,'Fireball','H1',"L#{@revision}"]
    when 'On Your Feet'
      @active=1
      mine(0)[:allies].first[:ready]=false
    when 'Bestial Wrath','Dark Pact'
      resolve(['play',0,card=='Dark Pact' ? 'Grimdron' : 'Bloodclaw',nil])
    when 'Deadly Poison','Crippling Poison'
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
