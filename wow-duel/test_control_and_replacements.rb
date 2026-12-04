require 'minitest/autorun'
require_relative 'duel'

class ControlAndReplacementsTest < Minitest::Test
  def setup
    @g=Duel.new(Array.new(2) { ['Quick Strike']*60 },rng:Random.new(4))
    step(@g.actor.zero? ? 'first' : 'second')
    2.times { step('keep') }
    passes
    2.times { |i| @g.mine(i)[:resources].concat(['Quick Strike']*30) }
  end
  def step(move) = @g.act(@g.actor,move)
  def passes = 2.times { step('pass') }
  def pick(v) = step("choose effect|#{v}")
  def p0 = @g.mine(0)
  def p1 = @g.mine(1)
  def enter(name,seat=0,id=nil) = @g.resolve(['play',seat,name,id])
  def ally(name,seat=0)
    enter(name,seat)
    @g.mine(seat)[:allies].last
  end
  def cast(name,id=nil)
    @g.mine[:hand]<<name
    step(['play',name,id].compact.join('|'))
    passes
  end
  def test_fire_shadow_healing_and_equipment
    cast('World in Flames')
    enter('Chromatic Cloak')
    enter('Eye of Flame')
    cast('Fireball','H2')
    assert_equal 10,p1[:hero][:damage]
    eye=p0[:armor].last
    step("use equipment|#{eye[:id]}|H2")
    passes
    assert_equal 12,p1[:hero][:damage]
    @g.destroy_equipment(p0[:armor].first[:id])
    enter('Shadowform')
    cast('Shadow Bolt','H2')
    assert_equal 16,p1[:hero][:damage]
    enter('Hide of the Wild')
    p0[:hero][:damage]=9
    p0[:hand] << 'Heal'
    step('play|Heal|H1')
    passes
    refute @g.view(0)[:attachments].any? { |a| a[:name]=='Shadowform' }
    passes
    assert_equal 1,p0[:hero][:damage]
  end

  def test_protection_and_target_rechecks
    cast('Holy Shield','H2')
    enter('Shadow Bolt',1,'H1')
    assert_equal 0,p0[:hero][:damage]
    @g.announce_battle_triggers
    passes
    assert_equal 3,p1[:hero][:damage]
    cast('Blessing of Protection','H1')
    enter('Shadow Bolt',0,'H2')
    assert_equal 3,p1[:hero][:damage]
    p0[:hand] << 'Divine Shield'
    p1[:hand] << 'Mind Blast'
    step('pass')
    step('play|Mind Blast|H1') if @g.legal.include?('play|Mind Blast|H1')
    # Put a targeted instant on the chain, then grant the hero protection.
    if @g.actor==1 && @g.view(0)[:chain].empty?
      p1[:hand] << 'Fire Blast'
      step('play|Fire Blast|H1')
    end
    step('pass') if @g.actor==1
    step('play|Divine Shield')
    passes
    pick('Decline') if @g.phase==:card_choice
    passes
    assert_equal 0,p0[:hero][:damage]
    step('pass')
    p1[:hand] << 'Fire Blast'
    refute_includes @g.legal,'play|Fire Blast|H1'
  end

  def test_control_and_polymorph
    target=ally('Lorekeeper Darian',1)
    cast('Mind Control',target[:id])
    assert_includes p0[:allies],target
    assert_equal 8,p0[:spent]
    p0[:hand] << 'Polymorph'
    step("play|Polymorph|#{target[:id]}")
    passes
    assert_includes p1[:allies],target
    passes
    assert_equal 'Sheep',target[:name]
    assert_equal 'Lorekeeper Darian',@g.view(0)[:players][1][:field].last[:name]
    @g.destroy_ally(target)
    assert_includes p1[:grave],'Lorekeeper Darian'
    refute_includes p1[:grave],'Sheep'
  end

  def test_helwen_and_infernal
    helwen=ally('Helwen')
    victim=ally('Brigg',1)
    helwen[:can_activate]=true
    step("charm|#{helwen[:id]}|#{victim[:id]}")
    passes
    assert_includes p0[:allies],victim
    @g.finish_turn
    @g.finish_turn
    pick('Stay exhausted')
    assert_includes p0[:allies],victim
    helwen[:ready]=true
    @g.check_damage
    assert_includes p1[:allies],victim
    infernal=ally('Infernal',1)
    @g.finish_turn
    passes
    pick('Give control')
    assert_includes p0[:allies],infernal
    assert_equal :uniqueness,@g.phase
    step("destroy|#{helwen[:id]}")
    @g.finish_turn
    passes
    pick('Quick Strike')
    @g.collect_triggers(:end)
    passes
    assert_equal 1,p1[:hero][:damage]
  end

  def test_secret_bid_and_kaal
    cast('Barak the Shamed')
    passes
    pick('3')
    assert_nil @g.view(1)[:choice_prompt]
    pick('Confirm')
    pick('4')
    pick('Confirm')
    assert_equal 4,p1[:hero][:damage]
    assert_equal 'Barak the Shamed',p1[:allies].first[:name]
    @g.destroy_ally(p1[:allies].first)
    assert_includes p0[:grave],'Barak the Shamed'
    p0[:grave].clear
    p0[:grave] << 'Brigg'
    p1[:grave] << 'Lorekeeper Darian'
    kaal=ally('Kaal Soulreaper')
    step("unleash souls|#{kaal[:id]}")
    passes
    assert_equal ['Brigg'],p0[:allies].map { |a| a[:name] }
    assert_equal ['Lorekeeper Darian'],p1[:allies].map { |a| a[:name] }
    assert_empty p0[:grave]
  end

  def test_resources_and_weapon_discount
    p0[:resources].clear
    p0[:resources].concat(['Quick Strike']*8)
    p1[:resources].clear
    p1[:resources] << 'Blink'
    victim=@g.resource_ids(1).first
    refute_includes @g.view(0)[:resource_labels][victim],'Blink'
    cast('Veil of Night')
    cast('Lobotomize',victim)
    assert_includes p1[:grave],'Blink'
    assert_equal 9,p0[:resources].size
    assert_equal 9,p0[:spent]
    p0[:spent]=0
    enter('Invulnerable Mail')
    armor=p0[:armor].last
    armor[:ready]=false
    step("consume resources|#{armor[:id]}|#{@g.resource_ids(0).first(2).join('~')}")
    passes
    assert armor[:ready]
    enter('Twig of the World Tree')
    w=p0[:weapons].first
    step("consume resources|#{w[:id]}|#{@g.resource_ids(0).last}")
    passes
    assert_equal 0,@g.strike_cost(p0,w)
    step('attack|H1|H2')
    passes
    step('strike')
    assert_equal 3,@g.strike_cost(p0,w)
  end

  def test_cruel_hand_and_elixir
    enter('The Cruel Hand of Timmy')
    step('attack|H1|H2')
    passes
    step('strike')
    passes
    passes
    passes
    pick(@g.resource_ids(1).last)
    assert_equal 29,p1[:resources].size
    enter('Noggenfogger Elixir')
    a=ally('Brigg')
    @g.instance_variable_get(:@rng).define_singleton_method(:rand) { |_| 1 }
    step("use equipment|#{p0[:items].first[:id]}")
    passes
    pick(a[:id])
    @g.hero_damage(1,[[a,10]])
    @g.check_damage
    assert_includes p0[:allies],a
    @g.finish_turn
    @g.check_damage
    refute_includes p0[:allies],a
  end

  def test_forbidden_knowledge_and_hearthstone
    p0[:deck].replace(['Blink','Heal'])
    cast('Forbidden Knowledge')
    assert_empty p0[:deck]
    p0[:hand] << 'Arcane Intellect'
    cast('Blink')
    assert_nil @g.view(1)[:choice_prompt]
    pick(@g.legal.find { |m| m.end_with?('Heal') }.split('|').last)
    assert_includes p0[:hand],'Heal'
    enter('Hearthstone')
    enter('Heartseeker',1)
    item=p0[:items].first
    step("keep equipment|#{item[:id]}")
    pick(item[:id])
    pick(p1[:weapons].first[:id])
    assert_match(/concession/,@g.result)
    next_game=Duel.new([['Hearthstone']*60,['Heartseeker']*60])
    next_game.restore_equipment(@g.carry_equipment)
    assert_equal 'Hearthstone',next_game.mine(0)[:items].first[:name]
    assert_equal 59,next_game.mine(1)[:deck].size
  end
end
