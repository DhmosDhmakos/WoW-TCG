require 'minitest/autorun'
require_relative 'duel'

class AzerothCombatPowersTest < Minitest::Test
  def setup
    @g = Duel.new(Array.new(2) { ['Quick Strike']*60 })
    step(@g.actor.zero? ? 'first' : 'second')
    2.times { step('keep') }
    passes
    2.times { |i| @g.mine(i)[:resources].concat(['Quick Strike']*40) }
  end

  def step(move) = @g.act(@g.actor,move)
  def passes = 2.times { step('pass') }

  def enter(name,seat=0)
    @g.resolve(['play',seat,name,nil])
    @g.mine(seat)[:allies].last
  end

  def use(ally,choice=nil)
    ally[:can_activate] = true
    step(['invoke',ally[:id],choice].compact.join('|'))
    passes
  end

  def cast(name,target=nil)
    @g.mine[:hand] << name
    step(['play',name,target].compact.join('|'))
    passes
  end

  def test_draw_restrictions_and_expiry
    cast('Brain Freeze')
    before=@g.mine[:hand].size
    cast('Blink')
    assert_equal before,@g.mine[:hand].size
    @g.finish_turn
    @g.draw_one(0)
    assert_equal before+1,@g.mine(0)[:hand].size
    fianna=enter('Fianna Spellbinder',1)
    use(fianna)
    assert_empty @g.mine(1)[:grave]
    @g.draw_one(0)
    assert_equal before+1,@g.mine(0)[:hand].size
  end

  def test_variable_powers
    seva=enter('Seva Shadowdancer')
    @g.find('H1')[:damage]=6
    use(seva,'H1:4')
    assert_equal 2,@g.find('H1')[:damage]
    darian=enter('Lorekeeper Darian')
    use(darian,'P2:3')
    assert_equal 3,@g.mine(1)[:grave].size
    panax=enter('Panax the Unstable')
    use(panax,'2')
    assert_equal 2,darian[:damage]
    assert_nil @g.find(panax[:id])
  end

  def test_sacrifice_costs_and_distinct_targets
    bizzik=enter('Bizzik Sparkcog')
    before=@g.mine[:hand].size
    use(bizzik,bizzik[:id])
    assert_equal before+1,@g.mine[:hand].size
    mezzik=enter('Mezzik Darkspark')
    brigg=enter('Brigg')
    use(mezzik,"#{brigg[:id]}:H2")
    assert_equal 1,@g.find('H2')[:damage]
    cast('Winter’s Grasp')
    ability=@g.view(0)[:attachments].last
    besh=enter('Besh’iah')
    use(besh,"#{besh[:id]}:#{ability[:id]}")
    assert_empty @g.view(0)[:attachments]
    target=enter('Brigg',1)
    cast('Sever the Cord',"#{mezzik[:id]}:#{target[:id]}")
    assert_nil @g.find(mezzik[:id])
    assert_nil @g.find(target[:id])
  end

  def test_entry_triggers_and_extra_turn
    watcher=enter('Watcher Mal’wi',1)
    ally=enter('Brigg')
    passes
    assert_equal 1,ally[:damage]
    leeroy=enter('Leeroy Jenkins')
    2.times { passes }
    refute ally[:ready]
    assert ally[:skip_ready]
    assert_nil @g.find(leeroy[:id])
    @g.mine(1)[:allies].delete(watcher)
    leeroy=enter('Leeroy Jenkins')
    passes
    use(leeroy)
    assert_includes @g.legal,"attack|#{leeroy[:id]}|H2"
    chromie=enter('Chromie')
    use(chromie)
    @g.finish_turn
    assert_equal 0,@g.view(0)[:active]
    refute_includes @g.mine(0)[:grave],'Chromie'
    refute ally[:ready]
  end

  def test_combat_escape_and_attack_tax
    enter('Ghost Wolf',1)
    enter('Winter’s Grasp',1)
    ally=enter('Brigg')
    ally[:born]=0
    spent=@g.mine[:spent]
    step("attack|#{ally[:id]}|H2")
    assert_equal spent+1,@g.mine[:spent]
    passes
    step('pass')
    step("invoke|#{@g.view(1)[:attachments].first[:id]}")
    passes
    assert_nil @g.view(0)[:combat]
    refute @g.find('H2')[:ready]
    ally[:ready]=true
    step("attack|#{ally[:id]}|H2")
    passes
    step('pass')
    cast('Blink')
    assert_nil @g.view(0)[:combat]
  end

  def test_snapjaw_and_brigg
    turtle=enter('Saltwater Snapjaw')
    use(turtle)
    @g.hero_damage(1,[[turtle,4]])
    assert_equal 0,turtle[:damage]
    brigg=enter('Brigg')
    enemy=enter('Lorekeeper Darian',1)
    enemy[:damage]=1
    brigg[:born]=0
    step("attack|#{brigg[:id]}|#{enemy[:id]}")
    4.times { passes }
    assert_nil @g.find(enemy[:id])
  end

  def test_weapon_strikes
    ['Heartseeker','Fang of the Crystal Spider','Flame Wrath','Truesilver Champion'].each do |name|
      setup
      enter(name)
      @g.hero_damage(0,[[@g.find('H2'),1]])
      step('attack|H1|H2')
      passes
      step('strike')
      if name=='Truesilver Champion'
        passes
        @g.hero_damage(1,[[@g.find('H1'),4]])
        assert_equal 1,@g.find('H1')[:damage]
      end
      passes
      passes
      case name
      when 'Heartseeker' then assert_equal 4,@g.find('H2')[:damage]
      when 'Fang of the Crystal Spider'
        passes
        step('pass')
        @g.mine[:hand] << 'Blink'
        refute_includes @g.legal,'play|Blink'
      when 'Flame Wrath'
        passes
        assert_equal 4,@g.find('H2')[:damage]
      end
    end
  end

  def test_argent_crusader
    enter('Argent Crusader',1)
    sizes=[0,1].map { |seat| @g.mine(seat)[:hand].size }
    @g.finish_turn
    passes
    assert_equal sizes.map { |n| n+1 },[0,1].map { |seat| @g.mine(seat)[:hand].size }
  end
end
