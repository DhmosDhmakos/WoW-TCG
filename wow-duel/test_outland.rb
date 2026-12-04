require 'minitest/autorun'
require_relative 'set_checklist'

class OutlandTest < Minitest::Test
  def setup
    @game = Duel.new([['Wrath']*60, ['Wrath']*60], rng: Random.new(7))
    step(@game.actor.zero? ? 'first' : 'second')
    2.times { step('keep') }
    passes
    @game.mine[:resources].concat(['Wrath']*20)
  end

  def step(move) = @game.act(@game.actor, move)
  def passes = 2.times { step('pass') }

  def cast(name, target=nil)
    @game.mine[:hand] << name
    step(['play', name, target].compact.join('|'))
    passes
  end

  def test_checklist_covers_each_number_and_preserves_existing_card_names
    rows = SetChecklist.rows.select { |row| row[:set] == 'outland' }
    assert_equal (1..246).to_a, rows.map { |row| row[:number].to_i }
    assert_equal 'Gahz’ridian', rows.fetch(234)[:name]
    assert rows.fetch(234)[:playable]
  end

  def test_removal_rejects_untargetable_allies
    cast('Norrund Grovewalker')
    protected_id = @game.mine[:allies].last[:id]
    cast('Karrok Scarrend')
    target = @game.mine[:allies].last[:id]
    @game.mine[:hand] << 'Ultimate Triumph'
    refute_includes @game.legal, "play|Ultimate Triumph|#{protected_id}"
    step("play|Ultimate Triumph|#{target}")
    passes
    assert_nil @game.find(target)
    assert_includes @game.mine[:grave], 'Karrok Scarrend'
  end

  def test_arcane_blast_discounts_additional_copies
    cast('Arcane Blast', 'H2')
    assert_equal 2, @game.play_cost(Duel::CARDS.fetch('Arcane Blast'))
    cast('Arcane Blast', 'H2')
    assert_equal 5, @game.mine[:spent]
    assert_equal 6, @game.find('H2')[:damage]
  end

  def test_kodo_roundup_pays_before_reward_resolves
    cast('Guruvan')
    ally = @game.mine[:allies].last
    @game.mine[:hand] << 'Kodo Roundup'
    step('place quest|Kodo Roundup')
    hand = @game.mine[:hand].size
    step("complete|Kodo Roundup|#{ally[:id]}")
    refute ally[:ready]
    passes
    assert_equal hand + 1, @game.mine[:hand].size
  end
end
