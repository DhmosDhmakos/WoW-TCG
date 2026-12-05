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

  def test_force_of_nature_creates_three_distinct_tokens
    cast('Force of Nature')
    allies = @game.mine[:allies]
    assert_equal ['Treant']*3, allies.map { |a| a[:name] }
    assert_equal 3, allies.map { |a| a[:id] }.uniq.size
    assert allies.all? { |a| a[:atk]==1 && a[:hp]==1 && a[:keys].include?('Ferocity') }
    assert Duel.card_restriction("Yanna Dai'shalan",'Treant')
  end

  def test_mana_jade_pays_before_opponent_can_respond
    cast('Mana Jade')
    before = @game.mine(0)[:hand].size
    spent = @game.mine(0)[:spent]
    step(@game.legal.find { |move| move.start_with?('invoke|') })
    assert_includes @game.mine(0)[:grave], 'Mana Jade'
    assert_equal spent+2, @game.mine(0)[:spent]
    assert_equal before, @game.mine(0)[:hand].size
    passes
    assert_equal before+3, @game.mine(0)[:hand].size
  end

  def test_miandra_prevents_one_damage_event
    cast('Miandra')
    ally = @game.mine[:allies].last
    cast('Arcane Blast',ally[:id])
    assert_equal 0, ally[:damage]
    cast('Arcane Blast',ally[:id])
    assert_equal 3, ally[:damage]
  end

  def test_exodar_healing_counts_copies_when_trigger_resolves
    @game.find('H1')[:damage]=5
    2.times do
      cast('Exodar Peacekeepers')
      step('choose effect|H1')
      passes
    end
    assert_equal 2, @game.find('H1')[:damage]
  end

  def test_untargetable_armor_can_still_prevent_damage
    cast('Sky-Hunter Swift Boots')
    boots=@game.mine[:armor].last
    @game.mine[:hand] << 'Defensive Breach'
    refute_includes @game.legal, "play|Defensive Breach|#{boots[:id]}"
    cast('Arcane Blast','H1')
    step('use armor')
    assert_equal 1, @game.find('H1')[:damage]
    refute boots[:ready]
  end

  def test_latro_grants_dual_wield_and_discounts_only_other_swords
    cast("Latro's Shifting Sword")
    first = @game.mine[:weapons].last
    cast('Krol Blade')
    second = @game.mine[:weapons].last
    assert @game.dual_wield?(@game.mine)
    assert_equal 2, @game.strike_cost(@game.mine,first)
    assert_equal 0, @game.strike_cost(@game.mine,second)
  end

  def test_redemption_draws_even_when_target_cost_exceeds_resources
    @game.mine[:resources].replace(['Wrath']*5)
    @game.mine[:grave] << 'Norrund Grovewalker'
    key = @game.mine[:grave].key(@game.mine[:grave].last)
    deck_size = @game.mine[:deck].size
    cast('Redemption',key)
    assert_empty @game.mine[:allies]
    assert_includes @game.mine[:grave], 'Norrund Grovewalker'
    assert_equal deck_size-1, @game.mine[:deck].size
  end
  def test_greatsword_places_a_defense_counter_after_combat_damage
    cast('Greatsword of Forlorn Visions')
    cast('Sky-Hunter Swift Boots')
    armor = @game.mine[:armor].last
    step('attack|H1|H2')
    passes
    step('strike')
    passes
    passes
    assert_equal 3, @game.find('H2')[:damage]
    assert_nil armor[:def_counters]
    passes
    assert_equal 1, armor[:def_counters]
    cast('Arcane Blast','H1')
    step('use armor')
    assert_equal 0, @game.find('H1')[:damage]
  end

  def test_fare_of_larkorwi_allows_only_the_first_response_ally
    name = "The Fare of Lar'korwi"
    @game.mine[:hand] << name
    step("place quest|#{name}")
    step("complete|#{name}")
    passes
    @game.mine(0)[:hand].concat(['Karrok Scarrend']*2)
    @game.mine(1)[:resources].concat(['Wrath']*3)
    @game.mine(1)[:hand] << 'Arcane Blast'
    step('pass')
    step('play|Arcane Blast|H1')
    step('pass')
    step('play|Karrok Scarrend')
    refute_includes @game.legal,'play|Karrok Scarrend'
    passes
    assert_equal 'Karrok Scarrend', @game.mine(0)[:allies].last[:name]
  end
  def test_incinerate_tracks_fire_damage_by_character_and_turn
    cast('Incinerate','H2')
    assert_equal 2, @game.find('H2')[:damage]
    cast('Incinerate','H2')
    assert_equal 6, @game.find('H2')[:damage]
    cast('Incinerate','H1')
    assert_equal 2, @game.find('H1')[:damage]
  end

  def test_holy_fire_ignores_prevention_for_both_damage_events
    target=@game.find('H2')
    target[:shield]=5
    cast('Holy Fire','H2')
    assert_equal 2, target[:damage]
    @game.collect_triggers(:ready)
    passes
    assert_equal 3, target[:damage]
    assert_equal 5, target[:shield]
  end

  def test_lifebloom_activation_keeps_host_after_sacrifice
    @game.find('H1')[:damage]=6
    cast('Lifebloom','H1')
    step(@game.legal.find { |move| move.start_with?('invoke|') })
    assert_includes @game.mine(0)[:grave],'Lifebloom'
    passes
    assert_equal 2, @game.find('H1')[:damage]
  end

  def test_life_arc_uses_amount_actually_healed
    cast('Karrok Scarrend')
    source=@game.mine[:allies].last
    source[:damage]=2
    @game.resolve(['play',1,'Karrok Scarrend',nil])
    target=@game.mine(1)[:allies].last
    cast('Life Arc',"#{source[:id]}:#{target[:id]}")
    assert_equal 0, source[:damage]
    assert_equal 2, target[:damage]
    cast('Life Arc',"#{source[:id]}:#{target[:id]}")
    assert_equal 2, target[:damage]
  end

  def test_corkis_ransom_returns_as_a_cost
    name="Corki's Ransom"
    @game.mine[:resources].replace(['Wrath'])
    @game.mine[:hand] << name
    step("place quest|#{name}")
    before=@game.mine[:hand].size
    step(@game.legal.find { |move| move.start_with?("complete|#{name}|") })
    assert_includes @game.mine(0)[:hand],name
    assert_equal ['Wrath'], @game.mine(0)[:resources]
    assert_equal 0, @game.funds(0)
    passes
    assert_equal before+2, @game.mine(0)[:hand].size
  end

  def test_lost_creates_ringo_and_draws_at_owners_start
    @game.mine[:hand] << 'Lost!'
    step('place quest|Lost!')
    step('complete|Lost!')
    passes
    assert_equal 'Ringo', @game.mine[:allies].last[:name]
    before=@game.mine[:hand].size
    @game.collect_triggers(:ready)
    passes
    assert_equal before+1,@game.mine[:hand].size
  end

  def test_gone_fishin_skips_only_its_controllers_next_turn
    cast("Gone Fishin'")
    before=@game.mine[:hand].size
    step(@game.legal.find { |move| move.start_with?('invoke|') })
    passes
    assert_equal before+3,@game.mine[:hand].size
    @game.finish_turn
    assert_equal 1,@game.actor
    @game.finish_turn
    assert_equal 1,@game.actor
    @game.finish_turn
    assert_equal 0,@game.actor
  end

  def test_thatia_chooses_shield_or_healing_before_responding
    @game=Duel.new([['Wrath']*60,['Wrath']*60],heroes:['Thatia Truthbringer','Warrax'])
    step(@game.actor.zero? ? 'first' : 'second')
    2.times { step('keep') }
    passes
    @game.mine[:resources].concat(['Wrath']*4)
    assert_includes @game.legal,'hero power|Thatia Truthbringer|heal:H1'
    step('hero power|Thatia Truthbringer|prevent:H1')
    passes
    assert_equal 4,@game.find('H1')[:shield]
    assert_nil Duel.card_restriction('Thatia Truthbringer','Divine Illumination')
  end
end
