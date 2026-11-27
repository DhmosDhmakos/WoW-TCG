require 'minitest/autorun'
require_relative 'duel'
require_relative 'bot'

class QuestEquipmentPetsTest < Minitest::Test
  def setup
    start('Elendril')
  end

  def start(hero)
    @g = Duel.new([['Quick Strike']*60,['Quick Strike']*60],heroes:[hero,'Warrax'],rng:Random.new(3))
    move(@g.actor==0 ? 'first' : 'second')
    2.times { move('keep') }
    passes
    2.times { |i| @g.mine(i)[:resources].concat(['Quick Strike']*50) }
  end

  def move(action) = @g.act(@g.actor,action)
  def passes = 2.times { move('pass') }
  def play(name,target=nil)
    @g.mine[:hand] << name
    move(['play',name,target].compact.join('|'))
    passes
  end

  def quest(name)
    @g.mine[:quests] << name
    @g.mine[:resources] << name
    move("complete|#{name}")
    passes
  end

  def test_eagle_eye_private_choice_and_order
    top = ['Arcane Shot','Bloodclaw','Rayder','Fury']
    @g.mine[:deck].concat(top.reverse)
    play('Eagle Eye')
    assert_includes @g.legal,'quest choice|Bloodclaw'
    assert_empty @g.view(1)[:moves]
    refute_match(/Bloodclaw/,@g.view(1)[:log].join)
    move('quest choice|Bloodclaw')
    move('quest choice|Rayder')
    move('quest choice|Fury')
    assert_equal ['Arcane Shot','Fury','Rayder'],@g.mine[:deck].first(3)
    assert_includes @g.mine[:hand],'Bloodclaw'
    assert_equal :action,@g.phase
  end

  def test_princess_opponent_chooses_from_revealed_cards
    @g.mine[:deck].concat(['Fury','Rayder'])
    quest('The Princess Trapped')
    assert_equal 1,@g.actor
    assert_match(/Rayder, Fury/,@g.view(1)[:log].last)
    move('quest choice|Rayder')
    assert_includes @g.mine(0)[:hand],'Rayder'
    assert_equal 'Fury',@g.mine(0)[:deck].first
  end

  def test_costs_are_paid_before_quest_reward
    %w[Bloodclaw Rayder].each { |n| play(n) }
    # The second Pet forces a choice before either player gets priority.
    move(@g.legal.first)
    play('Ironforge Guards')
    @g.mine[:quests] << 'The Love Potion'
    cost = @g.legal.find { |m| m.start_with?('complete|The Love Potion|') }
    before = @g.mine[:hand].size
    move(cost)
    assert @g.mine[:allies].none? { |a| a[:ready] }
    assert_equal before,@g.mine[:hand].size
    passes
    assert_equal before+1,@g.mine[:hand].size
  end

  def test_senzir_recovers_pet_chosen_on_resolution
    start('Sen’zir Beastwalker')
    move('hero power|Sen’zir Beastwalker')
    @g.mine[:grave] << 'Bloodclaw'
    passes
    key = @g.legal.fetch(0)
    assert_match(/recover pet\|Bloodclaw/,key)
    move(key)
    assert_includes @g.mine[:hand],'Bloodclaw'
  end

  def test_radak_pays_the_destroyed_pets_cost
    start('Radak Doombringer')
    play('Sarmoth')
    id = @g.mine[:allies].last[:id]
    available = @g.funds(0)
    move("hero power|Radak Doombringer|#{id}:H2")
    assert_equal available-3,@g.funds(0)
    assert_includes @g.mine[:grave],'Sarmoth'
    passes
    assert_equal 3,@g.find('H2')[:damage]
  end

  def test_elendril_selects_ranged_weapon_and_avoids_retaliation
    play('Krol Blade')
    play('Ancient Bone Bow')
    bow = @g.mine[:weapons].last
    move('hero power|Elendril')
    passes
    @g.find('H2')[:atk]=4
    move('attack|H1|H2')
    passes
    move("strike|#{bow[:id]}")
    passes while @g.phase!=:action
    assert_equal 5,@g.find('H2')[:damage]
    assert_equal 0,@g.find('H1')[:damage]
    assert @g.mine[:weapons].first[:ready]
  end

  def test_multiple_armor_prevents_in_owner_order
    @g.mine(1)[:armor].concat([{id:'E1',name:'Golem Skull Helm',ready:true},{id:'E2',name:'Draconian Deflector',ready:true}])
    play('Starfire','H2')
    move('use armor|E2')
    assert_equal :prevent,@g.phase
    move('use armor')
    assert_equal 0,@g.find('H2')[:damage]
  end

  def test_form_loss_can_be_answered_and_paid_return_is_delayed
    start('Thangal')
    play('Bear Form')
    assert_includes @g.find('H1')[:keys],'Protector'
    @g.mine[:hand] << 'Natural Selection'
    move('play|Natural Selection|damage:H2')
    passes
    assert_empty @g.view(0)[:attachments]
    passes
    move('pay to reclaim')
    passes
    refute_includes @g.mine[:hand],'Bear Form'
    passes
    passes
    assert_includes @g.mine[:hand],'Bear Form'
  end

  def test_multi_target_spells_offer_legal_orders_and_repeat_targets_only_by_clause
    play('Bloodclaw')
    play('Ironforge Guards')
    a,b=@g.mine[:allies].map { |ally| ally[:id] }
    ['Chain Lightning','Multi-Shot','Cleave','Lie in Wait','Ravenous Bite'].each do |name|
      @g.mine[:hand] << name
      assert_includes @g.legal,"play|#{name}|#{b}:#{a}"
      repeated = "play|#{name}|#{a}:#{a}"
      if ['Lie in Wait','Ravenous Bite'].include?(name)
        assert_includes @g.legal,repeated
      else
        refute_includes @g.legal,repeated
        assert_includes @g.legal,"play|#{name}|no targets"
      end
    end
  end

  def test_aimed_shot_uses_announced_x_and_hawk
    play('Aspect of the Hawk')
    before = @g.funds(0)
    play('Aimed Shot','H2:6')
    assert_equal before-7,@g.funds(0)
    assert_equal 7,@g.find('H2')[:damage]
  end

  def test_arcane_intellect_benefits_the_attached_heros_controller
    before = @g.mine(1)[:hand].size
    play('Arcane Intellect','H2')
    assert_equal before+1,@g.mine(1)[:hand].size
    assert_equal 10,@g.hand_limit(1)
    assert_equal 7,@g.hand_limit(0)
    play('Burn Away',@g.view(0)[:attachments].first[:id])
    assert_equal 7,@g.hand_limit(1)
  end

  def test_pain_requires_attached_characters_controller_to_discard
    before = @g.mine(1)[:hand].size
    play('Shadow Word: Pain','H2')
    assert_equal :effect_discard,@g.phase
    assert_equal 1,@g.actor
    move(@g.legal.first)
    assert_equal before-1,@g.mine(1)[:hand].size
    assert_equal 'H2',@g.view(0)[:attachments].first[:host]
  end

  def test_hierophant_heals_second_target_when_first_has_left
    play('Hierophant Caydiem')
    source = @g.mine[:allies].first
    play('Bloodclaw')
    pet = @g.mine[:allies].last
    @g.find('H1')[:damage] = 2
    move("use ally|#{source[:id]}|#{pet[:id]}:H1")
    @g.mine(0)[:allies].delete(pet)
    passes
    assert_equal 1,@g.find('H1')[:damage]
  end

  def test_elemental_focus_reduces_announcement_and_payment
    start('Grennan Stormspeaker')
    play('Elemental Focus')
    @g.mine[:spent] = @g.mine[:resources].size-2
    play('Lightning Bolt','H2')
    assert_equal 0,@g.funds(0)
    assert_equal 4,@g.find('H2')[:damage]
  end

  def test_shaman_and_paladin_starters
    decks = %w[grennan graccus].map { |n| Duel.load_deck(File.join(__dir__,"#{n}.json")) }
    assert_equal [60,60],decks.map { |_,cards| cards.size }
    [decks,decks.reverse].each do |pair|
      heroes,lists = pair.transpose
      game = Duel.new(lists,heroes:heroes,rng:Random.new(12))
      until game.result
        actor = game.actor
        game.act(actor,Bot.choose(game.view(actor),actor))
        flunk 'Match stalled' if game.revision>10000
      end
      assert_match(/wins/,game.result)
    end
  end

  def test_hunter_deck_completes_bot_matches_in_both_seats
    decks = %w[elendril tazo].map { |name| Duel.load_deck(File.join(__dir__,"#{name}.json")) }
    [decks,decks.reverse].each do |pair|
      heroes,lists = pair.transpose
      game = Duel.new(lists,heroes:heroes,rng:Random.new(14))
      until game.result
        actor = game.actor
        game.act(actor,Bot.choose(game.view(actor),actor))
        flunk 'Hunter match stalled' if game.revision>10000
      end
      assert_match(/wins/,game.result)
    end
  end
end
