require 'minitest/autorun'
require_relative 'dark_portal'

class DarkPortalTest < Minitest::Test
  def setup
    @game = Duel.new([['Wrath']*60,['Wrath']*60])
    step(@game.actor.zero? ? 'first' : 'second')
    2.times { step('keep') }
    passes
    @game.mine[:resources].concat(['Wrath']*60)
  end

  def step(move) = @game.act(@game.actor,move)
  def passes = 2.times { step('pass') }

  def cast(name,target=nil)
    @game.mine[:hand] << name
    step(['play',name,target].compact.join('|'))
    passes
  end

  def test_quest_card_choices_are_private_to_the_choosing_seat
    name = 'It’s a Secret to Everybody'
    @game.mine[:deck].concat(['Wrath', 'Wisp', 'Goldenmoon'])
    @game.mine[:hand] << name
    step("place quest|#{name}")
    step("complete|#{name}")
    passes

    assert_equal name, @game.view(0)[:quest_reward]
    assert_equal 3, @game.view(0)[:moves].size
    assert_nil @game.view(1)[:quest_reward]
    assert_empty @game.view(1)[:moves]
    step('quest choice|Wrath')
    assert_equal :quest_bottom, @game.phase
  end

  def test_exile_moves_a_card_out_of_the_graveyard_and_is_public
    grave = @game.mine[:grave]
    2.times { grave << 'Wisp' }
    @game.mine[:hand] << 'Alas, Andorhal'
    step('place quest|Alas, Andorhal')
    step("complete|Alas, Andorhal|P1 #{grave.key(grave.first)}")
    passes

    [0, 1].each do |viewer|
      player = @game.view(viewer)[:players][0]
      assert_equal ['Wisp'], player[:grave]
      assert_equal ['Wisp'], player[:exiled]
    end
  end

  def test_dark_portal_ally_activations
    names = ['Barnathrum, Lord of Pain','Bubula del Kissel','Korthas Greybeard','Miner Moggun','Tim']
    allies = names.map do |name|
      cast(name)
      @game.mine[:allies].last
    end
    refute @game.legal.any? { |move| move.start_with?("use ally|#{allies.first[:id]}") }
    allies.each { |ally| ally[:can_activate] = true }
    allies.first[:damage] = 1
    deck_size = @game.mine[:deck].size
    [nil,'H1','H1',nil,'H1'].each_with_index do |target,index|
      step(['use ally',allies[index][:id],target].compact.join('|'))
      passes
      refute allies[index][:ready]
    end
    assert_equal 2,allies.first[:damage]
    assert_includes @game.find('H1')[:keys],'Stealth'
    assert_equal 0,@game.find('H1')[:damage]
    assert_equal deck_size-2,@game.mine[:deck].size
    cast('Durdin Hammerhand')
    step("use ally|#{@game.mine[:allies].last[:id]}|H2")
    passes
    refute @game.find('H2')[:ready]
    cast('Scaramanga')
    hand = @game.mine[:hand].size
    step("use ally|#{@game.mine[:allies].last[:id]}")
    passes
    assert_equal hand+1,@game.mine[:hand].size
    assert_includes @game.mine[:grave],'Scaramanga'
  end

  def test_resource_and_token_entry_triggers
    before = @game.mine[:resources].size
    cast('Branu Wildbloom')
    spent = @game.mine[:spent]
    passes
    assert_equal before+1,@game.mine[:resources].size
    assert_equal spent+1,@game.mine[:spent]
    cast('Mya, Dragonling Wrangler')
    passes
    assert_equal 'Mechanical Dragonling',@game.mine[:allies].last[:name]
    assert Duel.card_restriction('Graccus','Mechanical Dragonling')
  end

  def test_fire_attachment_deals_damage_on_entry
    cast('Flame Shock','H2')
    assert_equal 2,@game.find('H2')[:damage]
    step(@game.legal.include?('pass') ? 'pass' : @game.legal.first) until @game.turn == 3
    passes until @game.find('H2')[:damage] == 3 || @game.phase == :action
    assert_equal 3,@game.find('H2')[:damage]
  end

  def test_pet_aura_and_resource_taxes
    cast('Hootie')
    pet = @game.mine[:allies].last
    assert_equal(-1,@game.find('H2')[:atk])
    cast('Protect the Master')
    assert_includes pet[:keys],'Protector'
    cast('Commanding Shout')
    assert_equal 3,pet[:hp]
    cast('Curse of Tongues','H1')
    spent = @game.mine[:spent]
    cast('Scorch','H2')
    assert_equal spent+1,@game.mine[:spent]
  end

  def test_wing_clip_and_deep_freeze_restrict_attacks
    cast('Bretander of the Claw')
    ally = @game.mine[:allies].last
    cast('Deep Freeze',ally[:id])
    assert_equal 2,ally[:damage]
    refute @game.attack_allowed?(ally,@game.find('H2'))
    cast('Wing Clip','H2')
    refute @game.attack_allowed?(@game.find('H2'),@game.find('H1'))
    assert_equal 1,@game.find('H2')[:damage]
  end

  def test_racial_deck_restrictions
    assert_nil Duel.card_restriction('Grennan Stormspeaker','War Stomp')
    assert Duel.card_restriction('Gorebelly','War Stomp')
    assert_nil Duel.card_restriction('Ta’zo',"Warcaller Zin'bawa")
    assert Duel.card_restriction('Grennan Stormspeaker',"Warcaller Zin'bawa")
  end

  def test_equipment_can_destroy_its_counterpart_during_resolution
    cast('The Immovable Object')
    shield=@game.mine[:armor].last
    @game.resolve(['play',1,'The Unstoppable Force',nil])
    step("use equipment|#{shield[:id]}")
    assert_empty @game.mine[:armor]
    assert_equal 1,@game.mine(1)[:weapons].size
    passes
    assert_empty @game.mine(1)[:weapons]
  end

  def test_shock_and_soothe_and_dampen_magic
    cast('Dampen Magic','H1')
    cast('Wrath','H1')
    assert_equal 2,@game.find('H1')[:damage]
    cast('Shock and Soothe','H2:H1')
    assert_equal 3,@game.find('H2')[:damage]
    assert_equal 0,@game.find('H1')[:damage]
  end

  def test_magiskull_cuffs_apply_only_to_the_next_ability
    cast('Magiskull Cuffs')
    step("use equipment|#{@game.mine[:armor].last[:id]}")
    passes
    cast('Viking Warhammer')
    spent=@game.mine[:spent]
    cast('Wrath','H2')
    assert_equal spent+1,@game.mine[:spent]
    cast('Wrath','H2')
    assert_equal spent+3,@game.mine[:spent]
  end

  def test_crushing_blow_offers_each_mode_and_resolves_surviving_target
    cast('Argent Defender')
    cast('Heartseeker')
    armor,staff=@game.mine[:armor].last,@game.mine[:weapons].last
    @game.mine[:hand]<<'Crushing Blow'
    [armor[:id],staff[:id],[armor[:id],staff[:id]].join(':')].each do |target|
      assert_includes @game.legal,"play|Crushing Blow|#{target}"
    end
    step("play|Crushing Blow|#{armor[:id]}:#{staff[:id]}")
    @game.destroy_equipment(staff[:id])
    passes
    assert_empty @game.mine[:armor]
    assert_includes @game.mine[:grave],'Crushing Blow'
  end

  def test_lazy_peons_enters_exhausted_and_pays_with_its_own_resource
    p=@game.mine
    p[:hand]<<'Lazy Peons'
    spent=p[:spent]
    step('place quest|Lazy Peons')
    assert_equal spent+1,p[:spent]
    refute @game.legal.any? { |m| m.start_with?('complete|Lazy Peons') }
    p[:spent]=0
    before=p[:hand].size
    step(@game.legal.find { |m| m.start_with?('complete|Lazy Peons') })
    assert_equal 1,p[:spent]
    passes
    assert_equal before+1,p[:hand].size
    assert_empty p[:quests]
  end

  def test_mind_vision_displays_opposing_hand_until_next_play_trigger_resolves
    cast('Mind Vision','P2')
    assert_equal @game.mine(1)[:hand],@game.view(0)[:players][1][:revealed_hand]
    refute @game.view(1)[:players][0][:revealed_hand]
    before=@game.mine[:hand].size
    @game.mine[:hand]<<'Wisp'
    step('play|Wisp')
    passes
    assert_nil @game.view(0)[:players][1][:revealed_hand]
    assert_equal before+1,@game.mine[:hand].size
    passes
    assert_equal 'Wisp',@game.mine[:allies].last[:name]
  end

  def test_wards_prevent_damage_and_use_charges
    cast('Inner Fire')
    ward=@game.view(0)[:attachments].last
    3.downto(1) do |charges|
      assert_equal charges,ward[:counters]
      cast('Wrath','H1')
      assert_equal 0,@game.find('H1')[:damage]
      passes
    end
    assert_includes @game.mine[:grave],'Inner Fire'
    cast('Wrath','H1')
    assert_equal 3,@game.find('H1')[:damage]
    cast('Power Word: Shield','H1')
    cast('Wrath','H1')
    passes
    assert_equal 3,@game.find('H1')[:damage]
    assert_includes @game.mine[:grave],'Power Word: Shield'
  end

  def test_ritual_sacrifice_pays_before_opponent_can_respond
    cast('Wisp')
    ally=@game.mine[:allies].last
    cast('Ritual Sacrifice')
    source=@game.view(0)[:attachments].last
    step("invoke|#{source[:id]}|#{ally[:id]}:H2")
    assert_empty @game.mine[:allies]
    assert_equal 0,@game.find('H2')[:damage]
    passes
    assert_equal 1,@game.find('H2')[:damage]
  end

  def test_travel_form_discount_is_consumed_by_one_quest
    cast('Travel Form')
    source=@game.view(0)[:attachments].last
    step("invoke|#{source[:id]}")
    refute @game.mine[:hero][:ready]
    passes
    @game.mine[:quests]<<'Alas, Andorhal'
    spent=@game.mine[:spent]
    step('complete|Alas, Andorhal')
    assert_equal spent+1,@game.mine[:spent]
    passes
    @game.mine[:quests]<<'Alas, Andorhal'
    step('complete|Alas, Andorhal')
    assert_equal spent+3,@game.mine[:spent]
  end

  def test_lightning_storm_allocates_damage_before_priority
    cast('Goldenmoon')
    cast('Julia Graves')
    a,b=@game.mine[:allies]
    @game.mine[:hand]<<'Lightning Storm'
    spent=@game.mine[:spent]
    step('play|Lightning Storm|3')
    assert_equal spent+5,@game.mine[:spent]
    step("choose effect|#{a[:id]}")
    step('choose effect|2')
    step("choose effect|#{b[:id]}")
    step('choose effect|1')
    assert_equal 0,a[:damage]
    passes
    assert_empty @game.mine[:allies]
  end

  def test_clara_can_remove_selected_graveyard_allies_instead_of_paying
    p=@game.mine
    5.times { p[:grave]<<'Goldenmoon' }
    p[:hand]<<'Clara Graves'
    p[:spent]=p[:resources].size
    step('play|Clara Graves|remove allies')
    while @game.phase==:card_choice
      step(@game.legal.first)
    end
    assert_equal 1,p[:grave].count('Goldenmoon')
    passes
    assert_equal 'Clara Graves',p[:allies].last[:name]
    assert_equal p[:resources].size,p[:spent]
  end

  def test_dual_wield_allows_two_distinct_melee_strikes
    cast('Dual Wield')
    2.times { cast('Heartseeker') }
    first,second=@game.mine[:weapons]
    step('attack|H1|H2')
    passes
    assert_equal :strike_attack,@game.phase
    step("strike|#{first[:id]}")
    assert_equal :strike_attack,@game.phase
    step('strike')
    assert_equal :attack,@game.phase
    refute first[:ready]
    refute second[:ready]
    assert_equal 2*Duel::CARDS['Heartseeker']['attack'],@game.find('H1')[:atk]
  end

  def test_fortune_telling_reveals_top_card_and_reverses_deck
    p=@game.mine
    p[:deck].replace(%w[Wrath Wisp Goldenmoon])
    cast('Fortune Telling')
    assert_equal 'Wrath',@game.view(1)[:players][0][:top_card]
    assert_equal %w[Goldenmoon Wisp Wrath],p[:deck]
    cast('Fortune Telling')
    assert_nil @game.view(1)[:players][0][:top_card]
    assert_equal %w[Wrath Wisp Goldenmoon],p[:deck]
  end

  def test_dramla_exiles_destroyed_allies_and_allows_plays_from_grave
    cast('Dramla Lifebender')
    p=@game.mine
    p[:grave]<<'Goldenmoon'
    step('play|Goldenmoon')
    assert_empty p[:grave]
    passes
    ally=p[:allies].last
    cast('Wrath',ally[:id])
    refute_includes p[:grave],'Goldenmoon'
    refute_includes p[:allies],ally
  end

  def test_blood_fury_pays_x_and_counts_only_while_attacking
    p=@game.mine
    p[:hand]<<'Blood Fury'
    spent=p[:spent]
    step('play|Blood Fury|3')
    assert_equal spent+7,p[:spent]
    passes
    assert_equal 0,p[:hero][:atk]
    step('attack|H1|H2')
    passes
    assert_equal 3,p[:hero][:atk]
  end

  def test_every_playable_printing_has_a_bundled_scan
    assert_equal 319,DarkPortal.rows.count { |row| row[:playable] }
    DarkPortal.rows.each do |row|
      front = "/scans/dark-portal/#{row[:number]}.jpg"
      assert_equal front, row[:image], row[:name]
      if Duel::HEROES.include?(row[:name])
        assert File.file?(File.join(__dir__, front.sub('.jpg','-back.jpg'))), row[:name]
      end
    end
  end

  def test_checklist_covers_each_collector_number_once
    assert_equal (1..319).to_a,DarkPortal.rows.map { |r| r[:number].to_i }
    DarkPortal.rows.select { |r| r[:playable] }.each do |r|
      assert Duel::CARDS.key?(r[:name]) || Duel::HEROES.include?(r[:name])
    end
  end

  def test_same_name_bonus_and_continuous_keyword
    2.times { cast('Bluffwatchers') }
    a,b=@game.mine[:allies]
    assert_equal [3,3],[a[:atk],b[:hp]]
    cast('Field Commander Olinnae')
    assert_includes b[:keys],'Protector'
    cast('Lessons in Lurking',b[:id])
    assert_includes b[:keys],'Stealth'
    cast('Legend of Mount Hyjal')
    assert_empty @game.mine[:allies]
  end

  def test_damage_prevention_and_damaged_target_restriction
    @game.mine[:hand] << 'Hammer of Wrath'
    refute_includes @game.legal,'play|Hammer of Wrath|H2'
    cast('Wrath','H2')
    cast('Desperate Block','H2')
    cast('Scorch','H2')
    assert_equal 3,@game.find('H2')[:damage]
    cast('Hammer of Wrath','H2')
    assert_equal 6,@game.find('H2')[:damage]
  end

  def test_silk_discards_two_and_greefer_blocks_opposing_quests
    name='A Donation of Silk'
    @game.mine[:hand] << name
    step("place quest|#{name}")
    hand=@game.mine[:hand].size
    step("complete|#{name}")
    passes
    2.times do
      assert_equal :effect_discard,@game.phase
      step(@game.legal.first)
    end
    assert_equal hand,@game.mine[:hand].size
    cast('Greefer')
    @game.mine(1)[:quests] << name
    @game.mine(1)[:resources].concat(['Wrath']*3)
    step('pass')
    refute_includes @game.legal,"complete|#{name}"
  end
  def test_ruby_draw_resolves_on_chain_and_morganis_can_respond
    ruby = @game.mine
    morganis = @game.mine(1)
    ruby[:hero][:name] = 'Ruby Gemsparkle'
    morganis[:hero][:name] = 'Morganis Blackvein'
    morganis[:resources].concat(['Wrath']*4)
    before = ruby[:hand].size
    step('hero power|Ruby Gemsparkle')
    assert_equal before,ruby[:hand].size
    step('pass')
    step('hero power|Morganis Blackvein')
    passes
    passes
    assert_equal before,ruby[:hand].size
    assert_equal 1,ruby[:power]
    assert_equal 1,morganis[:power]
  end

  def test_ruby_draws_two_when_unopposed
    @game.mine[:hero][:name] = 'Ruby Gemsparkle'
    before = @game.mine[:hand].size
    step('hero power|Ruby Gemsparkle')
    passes
    assert_equal before+2,@game.mine[:hand].size
    refute_includes @game.legal,'hero power|Ruby Gemsparkle'
  end
end
