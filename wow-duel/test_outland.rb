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
  def test_ozzati_flip_damages_only_the_opposing_party
    @game = Duel.new([['Wrath']*60, ['Wrath']*60], heroes: ['Ozzati','Warrax'])
    step(@game.actor.zero? ? 'first' : 'second')
    2.times { step('keep') }
    passes
    @game.mine[:resources].concat(['Wrath']*4)
    @game.resolve(['play',1,'Karrok Scarrend',nil])
    step('hero power|Ozzati')
    passes
    assert_equal 4, @game.mine[:spent]
    assert_equal 0, @game.find('H1')[:damage]
    assert_equal [1,1], @game.field(1).map { |character| character[:damage] }
    refute_includes @game.legal, 'hero power|Ozzati'
    assert_nil Duel.card_restriction('Ozzati','Pyroblast')
    assert_nil Duel.card_restriction('Ozzati','Heroic Presence')
    assert Duel.card_restriction('Ozzati','Cold Snap')
  end

  def test_amplify_magic_and_binding_heal
    @game.find('H1')[:damage] = 9
    @game.find('H2')[:damage] = 9
    cast('Amplify Magic','H1')
    cast('Binding Heal','H2')
    assert_equal [2,4], @game.characters.map { |c| c[:damage] }
  end

  def test_control_from_fugu_expires_after_the_turn
    cast('Fugu')
    source = @game.mine[:allies].last
    @game.resolve(['play',1,'Karrok Scarrend',nil])
    ally = @game.mine(1)[:allies].last
    source[:can_activate] = true
    step("use ally|#{source[:id]}|#{ally[:id]}")
    passes
    assert_includes @game.mine(0)[:allies], ally
    @game.finish_turn
    assert_includes @game.mine(1)[:allies], ally
  end

  def test_fizzle_checks_the_cost_on_the_chain
    @game.resolve(['play',0,'Karrok Scarrend',nil])
    @game.mine(1)[:resources].concat(['Wrath']*5)
    @game.mine(1)[:hand] << 'Fizzle'
    @game.mine[:hand] << 'Arcane Blast'
    step('play|Arcane Blast|H2')
    step('pass')
    move = @game.legal.find { |m| m.start_with?('play|Fizzle|') }
    refute_nil move
    step(move)
    passes
    assert_includes @game.mine(0)[:grave], 'Arcane Blast'
    assert_equal 0, @game.find('H2')[:damage]
  end

end
