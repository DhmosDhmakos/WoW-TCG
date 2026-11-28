require 'minitest/autorun'
require_relative 'duel'

class OngoingTriggersTest < Minitest::Test
  def setup
    @g=Duel.new(Array.new(2) { ['Quick Strike']*60 })
    step(@g.actor.zero? ? 'first' : 'second')
    2.times { step('keep') }
    passes
    2.times { |seat| @g.mine(seat)[:resources].concat(['Quick Strike']*50) }
  end

  def step(move) = @g.act(@g.actor,move)
  def passes = 2.times { step('pass') }
  def pick(value) = step("choose effect|#{value}")
  def player(seat=0) = @g.mine(seat)
  def enter(name,seat=0,host=nil) = @g.resolve(['play',seat,name,host])
  def ally(name,seat=0)
    enter(name,seat)
    player(seat)[:allies].last
  end
  def cast(name,target=nil)
    @g.mine[:hand] << name
    step(['play',name,target].compact.join('|'))
    passes
  end

  def test_private_topdeck_and_paid_draw
    enter('Track Humanoids',1)
    enter('Horns of Eranikus',1)
    player(1)[:deck] << 'Blink'
    @g.finish_turn
    armor=player(1)[:armor].first[:id]
    step("queue|#{armor}")
    passes
    assert_includes @g.view(1)[:choice_prompt],'Blink'
    assert_nil @g.view(0)[:choice_prompt]
    assert_empty @g.view(0)[:moves]
    pick('Put on bottom')
    assert_equal 'Blink',player(1)[:deck].first
    passes
    hand=player(1)[:hand].size
    pick('Pay 1')
    assert_equal hand+1,player(1)[:hand].size
    assert_equal 1,player(1)[:spent]
  end

  def test_search_and_graveyard_recovery
    player[:deck] << 'Heartseeker'
    cast('Herod’s Shoulder')
    passes
    pick('Heartseeker')
    assert_equal 'Heartseeker',player[:deck].last
    player[:grave] << 'Blink'
    player[:grave] << 'Brigg'
    cast('Whitemane’s Chapeau')
    passes
    key=player[:grave].key(player[:grave].first)
    pick(key)
    assert_includes player[:hand],'Blink'
    assert_equal ['Brigg'],player[:grave]
  end

  def test_weapon_powers
    enter('Gift of the Elven Magi')
    player[:deck] << 'Blink'
    step("use equipment|#{player[:weapons].first[:id]}")
    passes
    assert_includes @g.view(0)[:choice_prompt],'Blink'
    pick('Reveal and take')
    assert_includes player[:hand],'Blink'
    @g.destroy_equipment(player[:weapons].first[:id])
    player[:hero][:ready]=true
    enter('Illusionary Rod')
    original=player[:hand].dup
    step("use equipment|#{player[:weapons].first[:id]}")
    passes
    assert_empty player[:hand]
    @g.destroy_equipment(player[:weapons].first[:id])
    passes
    passes
    assert_equal original,player[:hand]
  end

  def test_wall_and_nightbloom
    enter('Wall of the Dead')
    wall=player[:armor].first
    player[:grave] << 'Brigg'
    step("add bone|#{wall[:id]}|#{player[:grave].key(player[:grave].first)}")
    assert_empty player[:grave]
    passes
    @g.hero_damage(1,[[player[:hero],2]])
    step('use armor')
    assert_equal 1,player[:hero][:damage]
    plant=ally('Nightbloom')
    plant[:can_activate]=true
    step("invoke|#{plant[:id]}")
    passes
    pick('Quick Strike')
    assert_equal 51,player[:resources].size
    assert_equal 2,player[:spent]
    assert_empty player[:quests]
  end

  def test_player_choices_for_gellrin_and_scream
    gellrin=ally('Gellrin of the Gallows')
    player(1)[:quests].concat(['Your Fortune Awaits You']*2)
    step("invoke|#{gellrin[:id]}|P2")
    passes
    assert_equal 1,@g.actor
    pick('Your Fortune Awaits You')
    assert_equal 1,player(1)[:quests].size
    assert_empty player[:grave]
    allies=4.times.map { ally('Brigg',1) }
    cast('Psychic Scream')
    3.times { |i| pick(allies[i+1][:id]) }
    assert_equal [allies.first],player(1)[:allies]
    assert_equal 3,player(1)[:hand].count('Brigg')
  end

  def test_weapon_attachments_and_rapid_fire
    enter('Heartseeker')
    weapon=player[:weapons].first
    cast('Rockbiter Weapon',weapon[:id])
    assert_equal 3,@g.weapon_attack(player,weapon)
    assert_includes player[:hero][:keys],'Protector'
    cast('Windfury Weapon',weapon[:id])
    step('attack|H1|H2')
    passes
    step('strike')
    passes
    pick('Pay 1')
    assert weapon[:ready]
    assert player[:hero][:ready]
    @g.end_combat
    @g.destroy_equipment(weapon[:id])
    @g.check_damage
    assert_empty @g.view(0)[:attachments]
    enter('Ancient Bone Bow')
    bow=player[:weapons].first
    cast('Rapid Fire')
    step('attack|H1|H2')
    passes
    step('strike')
    2.times { passes }
    pick('Pay 1')
    assert bow[:ready]
  end

  def test_windseer_and_green_whelp
    tarus=ally('Windseer Tarus')
    tarus[:born]=0
    enter('Green Whelp Armor',1)
    step("attack|#{tarus[:id]}|H2")
    passes
    passes
    pick('Pay 1')
    assert tarus[:ready]
    passes
    passes
    step('take damage')
    passes
    pick('Pay 2')
    assert_includes player[:hand],'Windseer Tarus'
    assert_empty player[:allies]
  end

  def test_agony_and_rain
    cast('Curse of Agony','H2')
    @g.finish_turn
    @g.finish_turn
    passes
    assert_equal 1,player(1)[:hero][:damage]
    @g.finish_turn
    @g.finish_turn
    passes
    assert_equal 3,player(1)[:hero][:damage]
    enter('Rain of Fire')
    @g.collect_triggers(:end)
    passes
    assert_equal 4,player(1)[:hero][:damage]
    @g.collect_triggers(:ready)
    rain=@g.view(0)[:attachments].last
    step("queue|#{rain[:id]}")
    passes
    passes
    pick('Destroy Rain of Fire')
    assert_includes player[:grave],'Rain of Fire'
  end

  def test_seals_poison_and_feral_rage
    enter('Maul',1)
    enter('Feral Rage',1)
    enter('Heartseeker')
    cast('Seal of Wisdom')
    enter('Blessing of Wisdom',1,'H1')
    blessing=@g.view(0)[:attachments].last
    step("invoke|#{blessing[:id]}")
    passes
    refute player[:hero][:ready]
    player[:hero][:ready]=true
    step('attack|H1|H2')
    passes
    step('strike')
    passes
    passes
    count=player[:hand].size
    passes
    assert_equal 1,@g.actor
    pick('Pay 1')
    passes
    assert_equal count+1,player[:hand].size
    cast('Deadly Poison','H2')
    seal=@g.view(0)[:attachments].find { |a| a[:name]=='Seal of Wisdom' }
    step("invoke|#{seal[:id]}")
    passes
    cast('Seal of Light')
    player[:hero][:damage]=5
    step("invoke|#{@g.view(0)[:attachments].last[:id]}")
    passes
    assert_equal 1,player[:hero][:damage]
    damage=player(1)[:hero][:damage]
    @g.collect_triggers(:ready)
    passes
    assert_equal damage+2,player(1)[:hero][:damage]
  end
end
