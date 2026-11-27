require 'minitest/autorun'
require_relative 'duel'

class SetPowersTest < Minitest::Test
  def setup
    @g = Duel.new([['Quick Strike']*60,['Quick Strike']*60],heroes:['Ta’zo','Litori Frostburn'])
    @g.act(@g.actor,@g.actor.zero? ? 'first' : 'second')
    2.times { step('keep') }
    passes
    2.times { |i| @g.mine(i)[:resources].concat(['Quick Strike']*20) }
  end
  def step(m) = @g.act(@g.actor,m)
  def passes = 2.times { step('pass') }
  def cast(n,target)
    @g.mine[:hand] << n
    step(['play',n,target].compact.join('|'))
  end

  def test_counterspell
    cast('Fireball','H2')
    step('pass')
    cast('Counterspell',@g.view(1)[:links].first[:id])
    passes
    assert_equal 0,@g.find('H2')[:damage]
    assert_empty @g.view(0)[:attachments]
    assert_includes @g.mine(0)[:grave],'Fireball'
    assert_equal 16,@g.funds(0)
  end

  def test_periodic_damage_and_dispel
    cast('Fireball','H2')
    passes
    assert_equal 4,@g.find('H2')[:damage]
    until @g.turn == 3
      @g.phase == :discard ? step(@g.legal.first) : step('pass')
    end
    passes
    assert_equal 5,@g.find('H2')[:damage]
    passes until @g.phase == :action
    cast('Burn Away',@g.view(0)[:attachments].first[:id])
    passes
    assert_empty @g.view(0)[:attachments]
  end

  def test_ongoing_applies_to_later_allies_until_dispelled
    cast('Battle Shout',nil)
    passes
    cast('Ironforge Guards',nil)
    passes
    first = @g.mine[:allies].last
    cast('Ironforge Guards',nil)
    passes
    assert_equal [2,2],[first[:atk],first[:hp]]
    cast('Burn Away',@g.view(0)[:attachments].first[:id])
    passes
    assert_equal [1,2],[first[:atk],first[:hp]]
    cast('Vanquish',@g.mine[:allies].last[:id])
    passes
    assert_equal 1,first[:hp]
  end

  def test_sacrifice_power_survives_the_source
    cast('Dorric the Martyr',nil)
    passes
    dorric = @g.mine[:allies].last
    cast('Kor Cindervein',nil)
    passes
    ally = @g.mine[:allies].last
    ally[:damage] = 2
    step("use ally|#{dorric[:id]}|#{ally[:id]}")
    assert_nil @g.find(dorric[:id])
    assert_equal 2,ally[:damage]
    passes
    assert_equal 0,ally[:damage]
  end

  def test_order_two_attachment_triggers
    %w[H1 H2].each { |id| cast('Rend',id); passes }
    until @g.turn == 3
      @g.phase == :discard ? step(@g.legal.first) : step('pass')
    end
    assert_equal :order_triggers,@g.phase
    step(@g.legal.first)
    assert_equal 2,@g.view(0)[:chain].size
    2.times { passes }
    assert_equal [1,1],[@g.find('H1')[:damage],@g.find('H2')[:damage]]
  end

  def test_bounce_is_optional_at_resolution
    cast('Karkas Deathhowl',nil)
    passes
    id = @g.mine[:allies].first[:id]
    step("target entry|#{id}")
    passes
    assert_equal :optional_entry,@g.phase
    step('decline_effect')
    assert @g.find(id)
    cast('Karkas Deathhowl',nil)
    passes
    step("target entry|#{id}")
    passes
    step('apply')
    assert_nil @g.find(id)
    assert_includes @g.mine[:hand],'Karkas Deathhowl'
  end

  def test_ready_at_end_and_heal_at_opposing_start
    cast('Kulan Earthguard',nil)
    passes
    guard = @g.mine[:allies].last
    guard[:ready] = false
    cast('Fa’tafi',nil)
    passes
    healer = @g.mine[:allies].last
    healer[:damage] = 3
    passes
    refute guard[:ready]
    passes
    assert guard[:ready]
    until @g.turn == 2
      @g.phase == :discard ? step(@g.legal.first) : step('pass')
    end
    assert_equal 3,healer[:damage]
    passes
    assert_equal 2,healer[:damage]
  end

  def test_confessor_pays_before_dispelling
    cast('Confessor Mildred',nil)
    passes
    cast('Rend','H1')
    passes
    source = @g.mine[:allies].last[:id]
    attachment = @g.view(0)[:attachments].first[:id]
    funds = @g.funds(0)
    step("use ally|#{source}|#{attachment}")
    assert_nil @g.find(source)
    assert_equal funds-2,@g.funds(0)
    assert_equal 1,@g.view(0)[:attachments].size
    passes
    assert_empty @g.view(0)[:attachments]
    assert_includes @g.mine[:grave],'Rend'
  end

  def test_prevented_frostbolt_allows_attack
    hero = @g.find('H1')
    @g.mine(0)[:armor] << {id:'E1',name:'Golem Skull Helm',ready:true}
    step('attack|H1|H2')
    step('pass')
    cast('Frostbolt','H1')
    passes
    step('use armor')
    refute hero[:frozen]
    passes
    assert_equal :attack,@g.phase
  end
end
