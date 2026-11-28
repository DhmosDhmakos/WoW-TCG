require 'minitest/autorun'
require_relative 'duel'

class TalentsAndTotemsTest < Minitest::Test
  def setup
    @g=Duel.new(Array.new(2) { ['Quick Strike']*60 },rng:Random.new(5))
    step(@g.actor.zero? ? 'first' : 'second')
    2.times { step('keep') }
    passes
    2.times { |i| @g.mine(i)[:resources].concat(['Quick Strike']*50) }
  end
  def step(move) = @g.act(@g.actor,move)
  def passes = 2.times { step('pass') }
  def pick(value) = step("choose effect|#{value}")
  def p0 = @g.mine(0)
  def p1 = @g.mine(1)
  def enter(card,seat=0,host=nil) = @g.resolve(['play',seat,card,host])
  def ally(card,seat=0)
    enter(card,seat)
    @g.mine(seat)[:allies].last
  end
  def cast(card,choice=nil)
    @g.mine[:hand] << card
    step(['play',card,choice].compact.join('|'))
    passes
  end

  def test_frost_recovery_and_combo_search
    %w[Frostbolt Frostbolt Blink].each { |name| p0[:grave] << name }
    p0[:grave] << 'Frost Nova'
    cast('Cold Snap','2')
    pick('Frostbolt')
    refute_includes @g.legal,'choose effect|Frostbolt'
    pick('Frost Nova')
    refute_includes p0[:grave],'Cold Snap'
    assert_equal 4,p0[:spent]
    p0[:deck].concat(['Backstab','Backstab'])
    cast('Premeditation')
    2.times { pick('Backstab') }
    assert_equal 2,p0[:hand].count('Backstab')
  end

  def test_finishing_moves_pay_selected_combos
    %w[Backstab Gouge Waylay].each { |n| p0[:grave] << n }
    p0[:hand] << 'Eviscerate'
    step('play|Eviscerate|H2~1')
    pick(p0[:grave].key(p0[:grave].last))
    passes
    assert_equal 3,p1[:hero][:damage]
    assert_includes p0[:grave],'Gouge'
    enter('Wall of the Dead',1)
    enter('Green Whelp Armor',1)
    armor=p1[:armor].map { |a| a[:id] }
    cast('Expose Armor',armor.join('~'))
    assert_empty p1[:armor]
    refute_includes p0[:grave],'Backstab'
  end

  def test_spiritual_healing_and_grayson
    grayson=ally('Lord Grayson Shadowbreaker')
    grayson[:born]=0
    p0[:hero][:damage]=8
    cast('Spiritual Healing')
    p0[:hand] << 'Smite'
    step('play|Smite|H2')
    pick('H1')
    passes
    assert_equal 6,p0[:hero][:damage]
    passes
    step("attack|#{grayson[:id]}|H2")
    passes
    pick('H1')
    passes
    assert_equal 4,p0[:hero][:damage]
  end

  def test_start_step_totems_and_modal_call
    earth=ally('Earthbind Totem')
    water=ally('Healing Stream Totem')
    fire=ally('Searing Totem')
    ally('Windfury Totem')
    enemy=ally('Brigg',1)
    enemy[:ready]=false
    p0[:hero][:damage]=3
    cast('Totemic Call','Earth + Fire + Water~H2')
    assert_equal 1,earth[:atk]
    assert_equal 2,p1[:hero][:damage]
    assert_equal 9,p0[:hand].size
    @g.finish_turn
    refute enemy[:ready]
    step("queue|#{water[:id]}")
    pick('H2')
    passes
    passes
    assert_equal 3,p1[:hero][:damage]
    assert_equal 2,p0[:hero][:damage]
    assert @g.ability_card?(fire[:name])
    assert_includes @g.spell_targets({'target'=>'ability permanent'},1),fire[:id]
    @g.destroy_ability(fire[:id])
    assert_nil @g.find(fire[:id])
  end

  def test_windfury_first_attack_and_totem_uniqueness
    cast('Windfury Totem')
    cast('Windfury Totem')
    step(@g.legal.first)
    assert_equal 1,p0[:allies].size
    step('attack|H1|H2')
    passes
    passes
    pick('Pay 1')
    assert p0[:hero][:ready]
    @g.end_combat
    step('attack|H1|H2')
    passes
    assert_empty @g.view(0)[:chain]
  end

  def test_soul_link_pact_and_spirit_healer
    pet=ally('Sarmoth')
    cast('Soul Link')
    a=@g.view(0)[:attachments].last
    step("link soul|#{a[:id]}|#{pet[:id]}")
    assert_equal 1,pet[:damage]
    passes
    assert_equal 1,p0[:hero][:shield]
    before=p0[:hand].size
    cast('Dark Pact',pet[:id])
    assert_nil @g.find(pet[:id])
    assert_equal before+3,p0[:hand].size
    cast('Spirit Healer')
    passes
    passes
    pick(p0[:grave].key(p0[:grave].find { |c| c=='Sarmoth' }))
    returned=p0[:allies].last
    assert_equal returned[:hp]-1,returned[:damage]
    refute_equal pet[:id],returned[:id]
  end

  def test_mortal_strike_cold_blood_and_last_stand
    target=ally('Lorekeeper Darian',1)
    enter('Heartseeker')
    cast('Mortal Strike',target[:id])
    @g.heal(target,5)
    assert_equal 2,target[:damage]
    cast('Cold Blood')
    @g.hero_damage(0,[[target,1]])
    passes
    assert_nil @g.find(target[:id])
    cast('Last Stand')
    assert_equal 50,p0[:hero][:hp]
    @g.collect_triggers(:ready)
    passes
    pick('Destroy Last Stand')
    assert_equal 30,p0[:hero][:hp]
  end

  def test_mocking_blow_and_corpsemonger
    attacker=ally('Brigg')
    attacker[:born]=0
    ally('Saltwater Snapjaw',1)
    enter('Mocking Blow',1,attacker[:id])
    refute_includes @g.legal,'pass'
    assert_equal ["attack|#{attacker[:id]}|H2"],@g.legal.grep(/attack\|#{attacker[:id]}\|/)
    caster=ally('Augustus Corpsemonger')
    caster[:can_activate]=true
    3.times { p0[:grave] << 'Brigg' }
    step("consume allies|#{caster[:id]}|#{attacker[:id]}")
    assert_empty p0[:grave]
    passes
    assert_nil @g.find(attacker[:id])
  end

  def test_shield_bash_alternate_cost
    enter('Wall of the Dead',1)
    p1[:resources].clear
    p0[:hand] << 'Blink'
    step('play|Blink')
    step('pass')
    p1[:hand] << 'Shield Bash'
    step("play|Shield Bash|H1~#{p1[:armor].first[:id]}")
    refute p1[:armor].first[:ready]
    passes
    pick(@g.view(1)[:links].last[:id])
    assert_empty @g.view(0)[:chain]
    assert_includes p0[:grave],'Blink'
    assert_equal 1,p0[:hero][:damage]
  end

  def test_equipment_targeting_and_attachment_transfer
    enter('Stronghold Gauntlets',1)
    enter('Heartseeker',1)
    enemy_weapon=p1[:weapons].first
    refute_includes @g.spell_targets({'target'=>'armor or weapon'},0),enemy_weapon[:id]
    assert_equal 2,@g.weapon_attack(p1,enemy_weapon)
    enter('Inventor’s Focal Sword')
    enter('Arcane Intellect',0,'H1')
    attachment=@g.view(0)[:attachments].last
    ally('Brigg')
    step("use equipment|#{p0[:weapons].first[:id]}|#{attachment[:id]}")
    passes
    assert_equal ['choose effect|H2'],@g.legal
    pick('H2')
    assert_equal 'H2',attachment[:host]
  end
end
