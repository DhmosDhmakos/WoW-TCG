require 'minitest/autorun'
require_relative 'play'

class TinkersTest < Minitest::Test
  def loaded(name) = Duel.load_deck(File.join(__dir__, "test_fixtures", "#{name}.json"))
  def setup
    heroes, decks = [loaded('tinkers'),loaded('sentinels')].transpose
    @g = Duel.new(decks, heroes: heroes, rng: Random.new(8))
    @g.act(@g.actor, @g.actor.zero? ? 'first' : 'second')
    2.times { step('keep') }
    passes
    2.times { |i| @g.mine(i)[:resources].concat(['Cerwyn'] * 15) }
  end
  def step(move) = @g.act(@g.actor, move)
  def passes = 2.times { step('pass') }
  def play(name)
    @g.mine[:hand] << name
    step("play|#{name}")
    passes
    @g.mine(0)[:allies].last
  end
  def test_partial_resolution_and_expiry
    fragile = play('Burdok Brewshot')
    source = play('Abbie Whizzleblade')
    assert_equal :trigger_targets, @g.phase
    refute_includes @g.legal, "Abbie trigger|H1|H1"
    step("Abbie trigger|#{source[:id]}|#{fragile[:id]}")
    assert_equal 6, source[:atk]
    step('pass')
    @g.mine(1)[:hand] << 'Quick Strike'
    step("play|Quick Strike|#{fragile[:id]}")
    passes
    assert_nil @g.find(fragile[:id])
    passes
    assert_equal 7, source[:atk]
    passes
    passes
    step(@g.legal.first) while @g.phase == :discard
    assert_equal 6, source[:atk]
  end
  def test_removed_source_does_not_cancel_announced_effect
    source = play('Abbie Whizzleblade')
    step('Abbie trigger|H1|H2')
    step('pass')
    @g.mine(1)[:hand].concat(['Quick Strike']*2)
    2.times { step("play|Quick Strike|#{source[:id]}") }
    3.times { passes }
    assert_nil @g.find(source[:id])
    assert_equal [1,-1], [@g.find('H1')[:atk], @g.find('H2')[:atk]]
  end
  def test_card_draw_uses_separate_chain_link
    @g.mine[:hand] << 'Kirjen Fizzgar'
    size = @g.mine[:hand].size
    step('play|Kirjen Fizzgar')
    passes
    assert_equal ['draw trigger Kirjen Fizzgar'], @g.view(0)[:chain]
    assert_equal size-1,@g.mine[:hand].size
    passes
    assert_equal size,@g.mine[:hand].size
  end
  def test_blaine_flip_cost_and_targets
    assert_equal 'Blaine Roberts',@g.mine[:hero][:name]
    refute_includes @g.legal,'battle cry'
    play('Golem Skull Helm')
    id = @g.mine[:armor].first[:id]
    funds = @g.funds(0)
    step("Blaine flip|#{id}")
    assert_equal funds-2,@g.funds(0)
    refute_includes @g.legal,"Blaine flip|#{id}"
    passes
    assert_empty @g.mine[:armor]
  end
  def test_both_matchups_in_both_seats
    %w[vanguard sentinels].product([true,false]).each do |opp, first|
      lists = [loaded('tinkers'),loaded(opp)]
      lists.reverse! unless first
      heroes, decks = lists.transpose
      25.times do |seed|
        g = Duel.new(decks, heroes: heroes,rng: Random.new(seed))
        until g.result
          actor = g.actor
          g.act(actor,Bot.choose(g.view(actor),actor))
          flunk "Stalled on seed #{seed}" if g.revision > 10000
        end
        assert_match(/wins/,g.result)
      end
    end
  end
end
