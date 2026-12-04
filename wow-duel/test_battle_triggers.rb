require 'minitest/autorun'
require_relative 'duel'

class BattleTriggersTest < Minitest::Test
  def setup
    @g=Duel.new(Array.new(2) { ['Quick Strike']*60 },rng:Random.new(3))
    step(@g.actor.zero? ? 'first' : 'second')
    2.times { step('keep') }
    passes
    2.times { |i| @g.mine(i)[:resources].concat(['Quick Strike']*60) }
  end

  def step(move) = @g.act(@g.actor,move)
  def passes = 2.times { step('pass') }
  def pick(v) = step("choose effect|#{v}")
  def p0 = @g.mine(0)
  def p1 = @g.mine(1)
  def enter(card,seat=0,host=nil) = @g.resolve(['play',seat,card,host])
  def ally(card,seat=0)
    enter(card,seat)
    @g.mine(seat)[:allies].last
  end
  def cast(card,target=nil)
    @g.mine[:hand] << card
    step(['play',card,target].compact.join('|'))
    passes
  end

  def test_sacrifice_triggers_and_same_named_search
    enter('Circle of Life')
    masten=ally('Masten Everspirit')
    enemy=ally('Arnold Flem',1)
    p0[:deck] << 'Masten Everspirit'
    p0[:hand] << 'Sever the Cord'
    step("play|Sever the Cord|#{masten[:id]}:#{enemy[:id]}")
    step(@g.legal.find { |m| m.include?('Circle of Life') })
    passes
    pick('Return to hand')
    assert_includes p0[:hand],'Masten Everspirit'
    passes
    pick('Masten Everspirit')
    refute p0[:allies].first[:ready]
    refute_equal masten[:id],p0[:allies].first[:id]
    passes
    passes
    assert_equal 1,p0[:hero][:damage]
    passes
    pick('Decline')
    assert_empty p1[:allies]
  end

  def test_delayed_destruction_discards
    victim=ally('Ironforge Guards',1)
    enter('Corruption',0,victim[:id])
    cast('Shadow Bolt',victim[:id])
    if @g.find(victim[:id])
      @g.hero_damage(0,[[victim,5]])
      @g.check_damage
      @g.announce_battle_triggers
    end
    original=p1[:hand].size
    2.times do
      passes
      assert_equal :effect_discard,@g.phase
      step(@g.legal.first)
    end
    assert_equal original-2,p1[:hand].size
    assert_includes p0[:grave],'Corruption'
  end

  def test_damage_modifiers_and_aura_limit
    cast('Berserker Stance')
    @g.hero_damage(0,[[p1[:hero],2]])
    assert_equal 3,p1[:hero][:damage]
    cast('Defensive Stance')
    step("destroy|#{@g.view(0)[:attachments].first[:id]}")
    assert_includes p0[:hero][:keys],'Protector'
    enter('Devotion Aura',0)
    @g.hero_damage(1,[[p0[:hero],3]])
    assert_equal 1,p0[:hero][:damage]
    @g.hero_damage(1,[[p0[:hero],3]],bypass:true)
    assert_equal 4,p0[:hero][:damage]
    @g.hero_damage(0,[[p1[:hero],2]])
    assert_equal 4,p1[:hero][:damage]
  end

  def test_attack_target_before_optional_exhaust
    voss=ally('Voss Treebender')
    voss[:born]=0
    step("attack|#{voss[:id]}|H2")
    passes
    pick('H2')
    assert_equal ['H2'],@g.view(0)[:links].last[:targets]
    assert_includes @g.view(0)[:chain].last,p1[:hero][:name]
    passes
    pick('Exhaust')
    refute p1[:hero][:ready]
    @g.end_combat
    armor='Green Whelp Armor'
    enter(armor,1)
    gartok=ally('Gartok Skullsplitter')
    gartok[:born]=0
    step("attack|#{gartok[:id]}|H2")
    passes
    passes
    pick('Decline')
    assert p1[:armor].first[:ready]
  end

  def test_skorn_and_vexra_damage
    skorn=ally('Skorn, Mistress of Shadow')
    vexra=ally('Vexra Darkfall',1)
    @g.hero_damage(0,[[vexra,2]])
    @g.check_damage
    @g.announce_battle_triggers
    pick('H1')
    passes
    assert_equal p0[:hand].size,p0[:hero][:damage]
    passes
    assert_equal 2,p1[:hero][:damage]
    assert @g.find(skorn[:id])
  end

  def test_crippling_poison_and_retribution
    enter('Retribution Aura',1)
    enter('Heartseeker')
    step('attack|H1|H2')
    passes
    step('strike')
    passes
    passes
    passes
    assert_equal 1,p0[:hero][:damage]
    cast('Crippling Poison','H2')
    @g.finish_turn
    passes
    pick('Pay 3')
    assert_equal 3,p1[:spent]
    assert p1[:hero][:ready]
    @g.finish_turn
    passes
    pick('Exhaust')
    refute p1[:hero][:ready]
  end

  def test_skewer_face_smash_and_ophelia
    source=ally('Ophelia Barrows')
    victim=ally('Lorekeeper Darian',1)
    cast('Skewer',victim[:id])
    pick(source[:id])
    assert_equal 1,victim[:damage]
    cast('Face Smash',source[:id])
    refute_includes @g.legal,"smash|#{source[:id]}|#{victim[:id]}"
    source[:can_activate]=true
    step("smash|#{source[:id]}|#{victim[:id]}")
    passes
    source[:damage]=2
    step(@g.legal.find { |m| m.start_with?('purify grave') })
    passes
    assert_empty p1[:grave]
    assert_equal 1,source[:damage]
  end

  def test_rise_and_selective_cleanse
    p0[:hand].clear
    p0[:hero][:damage]=12
    cast('Rise to the Challenge')
    assert_equal [0,40,7],[p0[:hero][:damage],p0[:hero][:hp],p0[:hand].size]
    enter('Corruption',1,'H1')
    cast('Cleanse','H1')
    bad=@g.view(0)[:attachments].last
    pick(bad[:id])
    pick('Decline')
    assert_equal ['Rise to the Challenge'],@g.view(0)[:attachments].map { |a| a[:name] }
    assert_includes p1[:grave],'Corruption'
  end

  def test_landro_refill_and_reflip_cost
    landro=ally('Landro Longshot')
    landro[:can_activate]=true
    rng=@g.instance_variable_get(:@rng)
    results=[1,0]
    rng.define_singleton_method(:rand) { |_| results.shift }
    before=p0[:hand].size
    step("gamble|#{landro[:id]}|Quick Strike")
    passes
    pick('Pay 2')
    assert_equal before+1,p0[:hand].size
    assert_equal 3,p0[:spent]
    refute landro[:ready]
  end

  def test_headmasters_charge_and_shatterer
    enter('Headmaster’s Charge')
    p0[:hand] << 'Blink'
    step('play|Blink')
    before=p0[:hand].size
    passes
    pick('H1')
    passes
    assert_equal before+2,p0[:hand].size
    refute p0[:hero][:ready]
    @g.destroy_equipment(p0[:weapons].first[:id])
    p0[:hero][:ready]=true
    enter('The Shatterer')
    enter('Heartseeker',1)
    step('attack|H1|H2')
    passes
    step('strike')
    passes
    step('skip')
    passes
    passes
    pick('Destroy a weapon')
    pick(p1[:weapons].first[:id])
    assert_empty p1[:weapons]
  end
end
