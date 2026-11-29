require 'minitest/autorun'
require_relative 'play'

class DuelTest < Minitest::Test
  def setup
    @decks = %w[vanguard sentinels].map { |n| Duel.deck(File.join(__dir__, "test_fixtures", "#{n}.json")) }
    @g = Duel.new(@decks, rng: Random.new(8))
    2.times { |i| @g.mine(i)[:deck] = ['Cerwyn'] * 60 }
    step('first')
    @a = @g.actor
    @b = 1-@a
    step('keep')
    step('keep')
    passes
    assert_equal :action, @g.phase
  end
  def step(move) = @g.act(@g.actor, move)
  def passes
    2.times { step('pass') }
  end
  def stock(i, *names)
    @g.mine(i)[:hand].concat(names)
    @g.mine(i)[:resources].concat(['Cerwyn'] * 10)
  end
  def cast(name, target = nil)
    step(['play',name,target].compact.join('|'))
    passes
  end
  def ally(name)
    stock(@a, name)
    cast(name)
    @g.mine(@a)[:allies].last
  end
  def test_first_draw_mulligan_and_turn
    assert_equal 7, @g.mine(@a)[:hand].size
    passes
    passes
    passes
    assert_equal :draw, @g.phase
    assert_equal 8, @g.mine(@b)[:hand].size
    passes
    passes
    passes
    assert_equal :discard, @g.phase
    step('discard|Cerwyn')
    assert_equal :ready, @g.phase
  end
  def test_turn_draw_and_fortune_reward_count_duplicate_copies_in_both_views
    @g.mine(@b)[:hand] = ['Cerwyn'] * 4
    stock(@b,'Your Fortune Awaits You')
    3.times { passes }
    assert_equal :draw,@g.phase
    assert_equal 6,@g.view(@b)[:hand].size
    passes
    step('place quest|Your Fortune Awaits You')
    assert_empty @g.view(@b)[:chain]
    step('complete|Your Fortune Awaits You')
    assert_equal 5,@g.view(@b)[:hand].size
    passes
    assert_equal ['Cerwyn']*6,@g.view(@b)[:hand]
    assert_equal 6,@g.view(@a)[:players][@b][:hand]
  end

  def test_resource_hidden_and_limit
    stock(@a, 'Burdok Brewshot')
    step('resource|Burdok Brewshot')
    refute_includes JSON.generate(@g.view(@b)), 'Burdok Brewshot'
    assert_empty @g.view(@a)[:chain]
    assert_equal @a,@g.actor
    refute @g.legal.any? { |m| m.start_with?('resource|') }
    assert_equal 11, @g.funds(@a)
  end
  def test_chain_removes_target_and_costs_remain_paid
    c = ally('Corin Stallnorth')
    stock(@a,'Quick Strike')
    stock(@b,'Quick Strike','Quick Strike')
    step("play|Quick Strike|#{c[:id]}")
    step('pass')
    2.times { step("play|Quick Strike|#{c[:id]}") }
    3.times { passes }
    assert_nil @g.find(c[:id])
    assert_equal 2, @g.mine(@b)[:grave].count('Quick Strike')
    assert_equal 1, @g.mine(@a)[:grave].count('Quick Strike')
    assert_equal 4, @g.funds(@b)
  end
  def test_fresh_and_ferocious_attackers
    fresh = ally('Cerwyn')
    fast = ally('Kelsa Wildfire')
    id = @g.mine(@b)[:hero][:id]
    refute_includes @g.legal, "attack|#{fresh[:id]}|#{id}"
    step("attack|#{fast[:id]}|#{id}")
    passes
    refute fast[:ready]
    passes
    passes
    assert_equal 1, @g.mine(@b)[:hero][:damage]
  end
  def test_hero_boost_reaches_later_allies_and_expires
    stock(@a)
    step('battle cry')
    passes
    c = ally('Cerwyn')
    assert_equal 2, c[:atk]
    passes
    passes
    assert_equal 1, c[:atk]
    refute_includes @g.legal, 'battle cry'
  end
  def test_stolen_turn_and_illegal_input_are_atomic
    before = JSON.generate(@g.view(@a))
    assert_raises(ArgumentError) { @g.act(@b,'pass') }
    assert_raises(ArgumentError) { step('play|Made Up') }
    assert_equal before, JSON.generate(@g.view(@a))
  end
  def test_quest_faces_down_as_cost
    stock(@a,'Gahz’ridian')
    step('place quest|Gahz’ridian')
    assert_empty @g.view(@a)[:chain]
    before = @g.mine(@a)[:hand].size
    step('complete|Gahz’ridian')
    assert_empty @g.mine(@a)[:quests]
    assert_equal before, @g.mine(@a)[:hand].size
    passes
    assert_equal before + 2, @g.mine(@a)[:hand].size
  end
  def test_armor_prevents_lethal_damage
    stock(@a,'Golem Skull Helm','Quick Strike')
    cast('Golem Skull Helm')
    hero = @g.mine(@a)[:hero]
    hero[:damage] = 29
    cast('Quick Strike', hero[:id])
    assert_equal :prevent, @g.phase
    step('use armor')
    assert_equal 29, hero[:damage]
    refute @g.mine(@a)[:armor].first[:ready]
    assert_nil @g.result
  end
  def test_weapon_removed_during_attack_window
    stock(@a,'Krol Blade')
    stock(@b,'Defensive Breach')
    cast('Krol Blade')
    step("attack|#{@g.mine(@a)[:hero][:id]}|#{@g.mine(@b)[:hero][:id]}")
    passes
    step('strike')
    assert_equal 3, @g.mine(@a)[:hero][:atk]
    step('pass')
    cast('Defensive Breach', @g.mine(@a)[:weapons].first[:id])
    assert_equal 0, @g.mine(@a)[:hero][:atk]
    passes
    passes
    assert_equal 0, @g.mine(@b)[:hero][:damage]
  end
  def test_choose_weapon_to_destroy
    stock(@a,'Krol Blade','Fel Iron Hatchet')
    cast('Krol Blade')
    cast('Fel Iron Hatchet')
    assert_equal :uniqueness, @g.phase
    step("destroy|#{@g.mine(@a)[:weapons].first[:id]}")
    assert_equal ['Fel Iron Hatchet'], @g.mine(@a)[:weapons].map { |w| w[:name] }
  end
  def test_protector_redirects_and_damage_is_simultaneous
    attacker = ally('Burdok Brewshot')
    attacker[:born] = 0
    guard = {id: 'guard', name: 'Knight Karia', atk: 4, hp: 1, damage: 0,
             ready: true, born: @g.turn, keys: ['Protector']}
    @g.mine(@b)[:allies] << guard
    step("attack|#{attacker[:id]}|#{@g.mine(@b)[:hero][:id]}")
    passes
    passes
    step('protect|guard')
    passes
    assert_nil @g.find('guard')
    assert_nil @g.find(attacker[:id])
    assert_equal 0, @g.mine(@b)[:hero][:damage]
  end
  def test_stealth_elusive_and_long_range
    attacker = ally('Targus Roughblade')
    attacker[:born] = 0
    enemy = {id: 'elusive', name: 'Apprentice Teep', atk: 2, hp: 1, damage: 0,
             ready: true, born: 0, keys: ['Elusive']}
    guard = enemy.merge(id: 'guard', name: 'Knight Karia', keys: ['Protector'], atk: 4)
    @g.mine(@b)[:allies].concat([enemy,guard])
    refute_includes @g.legal, "attack|#{attacker[:id]}|elusive"
    step("attack|#{attacker[:id]}|#{@g.mine(@b)[:hero][:id]}")
    passes
    passes
    assert_equal :defend, @g.phase
    passes
    ranged = ally('Gareth Ironshot')
    ranged[:born] = 0
    step("attack|#{ranged[:id]}|guard")
    3.times { passes }
    assert_equal 0, ranged[:damage]
    assert_nil @g.find('guard')
  end
  def test_drawing_from_empty_deck
    @g.mine(@b)[:deck].clear
    3.times { passes }
    assert_equal "Player #{@a+1} wins by decking.", @g.result
    assert_empty @g.legal
  end
  def test_bot_matches
    100.times do |seed|
      g = Duel.new(@decks,rng: Random.new(seed))
      until g.result
        seat = g.actor
        g.act(seat,Bot.choose(g.view(seat),seat))
        flunk "Game stalled at seed #{seed}" if g.revision > 10_000
      end
      assert_match(/wins/,g.result)
    end
  end
end
