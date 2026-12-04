require 'minitest/autorun'
require_relative 'rules_survey'

class RulesSurveyTest < Minitest::Test
  # Real entries from the Official Card Reference, including the page header
  # noise and wrapped lines of the PDF extract.
  SAMPLE = <<~TEXT
    WoW TCG OCR – 04 09 2013 1 / 185
    Aaron Goodchilde, 2, Alliance (Tomb-73R)
    Ally—Human Warrior, 1 [Melee] / 3 Health
    Eternal, Protector <p> When this ally is
    destroyed, your hero may deal 1 melee damage
    to target damaged ally for each resource you
    control.
    Absolute Poise, 3, Warrior (Drums-83U)
    Instant Ability—Protection
    Interrupt target ability or equipment.
    Abyss Walker’s Boots, 2, MaPrLo (Legion-255U)
    Equipment—Armor—Cloth, Feet (1), 1 DEF
    [Activate] >>> Remove target card in a
    graveyard from the game.
    Abbie Whizzleblade, 6, Alliance (Twilight-105C)
    Ally—Gnome Rogue, 6 [Melee] / 4 Health
    When this ally enters play, target hero or ally has +1 ATK and a second target hero or ally has -1 ATK this turn.
  TEXT

  def vocab(*words) = RulesSurvey.vocabulary(words)

  def classify(text, name = 'Test Card', words = [])
    RulesSurvey.classify_paragraph(text, name, vocab(*words))
  end

  def test_entries_are_split_by_type_line_and_noise_is_dropped
    entries = CardReference.parse(SAMPLE)
    assert_equal ['Aaron Goodchilde', 'Absolute Poise', 'Abyss Walker’s Boots', 'Abbie Whizzleblade'], entries.map(&:name)
    assert_equal 'Ally—Human Warrior, 1 [Melee] / 3 Health', entries.first.type_line
    assert_equal 'Instant Ability—Protection', entries[1].type_line
    assert_equal 'Interrupt target ability or equipment.', entries[1].body
    assert_equal 'Aaron Goodchilde, 2, Alliance (Tomb-73R)', entries.first.header
    assert entries.first.body.start_with?('Eternal, Protector <p> When this ally is destroyed,')
    assert entries.first.body.end_with?('each resource you control.')
  end

  def test_printings_that_wrap_onto_their_own_line_stay_with_their_card
    text = "Abacus of Violent Odds, 3, DrHuPaRoShWa\n(Outland-208E)\nEquipment—Item, Trinket (2)\n" \
           "When your hero attacks, roll a die.\n"
    entry = CardReference.parse(text).first
    assert_equal 'Abacus of Violent Odds', entry.name
    assert_equal 'When your hero attacks, roll a die.', entry.body
  end

  def test_keywords_need_to_stand_alone_often_enough_to_count
    entry = ->(body) { CardReference::Entry.new(header: 'X', name: 'X', type_line: 'Ally', body: body) }
    entries = Array.new(5) { entry.call('Protector') } + Array.new(4) { entry.call('Elusive') }
    assert_equal ['Protector'], RulesSurvey.keywords(entries)
  end

  def test_keyword_and_deck_construction_paragraphs_are_not_powers
    assert_equal :keyword, classify('Eternal, Protector', 'Test Card', %w[Eternal Protector]).kind
    talent = classify('Protection Talent (You can’t put Assassination Talents or Subtlety Talents in your deck.)')
    assert_equal :deck_restriction, talent.kind
    assert_equal :quest_cost, classify('Pay (2) to complete this quest.').kind
    assert_empty talent.primitives
  end

  def test_triggered_ability_names_its_event_primitives_and_scaling
    text = 'When this ally is destroyed, your hero may deal 1 melee damage to target damaged ally for each resource you control.'
    paragraph = classify(text, 'Aaron Goodchilde')
    assert_equal :triggered, paragraph.kind
    assert_equal [:leaves_play], paragraph.events
    assert_equal %i[damage resource], paragraph.primitives
    assert paragraph.scales
    refute paragraph.condition
  end

  def test_activated_ability_and_reward
    activated = classify('[Activate] >>> Remove target card in a graveyard from the game.')
    assert_equal :activated, activated.kind
    assert_equal %i[remove_game graveyard], activated.primitives
    reward = classify('Reward: Draw a card.')
    assert_equal :quest_reward, reward.kind
    assert_equal [:draw], reward.primitives
  end

  def test_this_card_and_its_own_name_count_as_the_subject_of_a_static_effect
    assert_equal :static, classify('This ally has +1 / +1 for each card in your hand.').kind
    assert_equal :static, classify('Hummel has Resistance to each opposing ally’s damage type.', 'Hummel').kind
    assert_equal [:stat_mod], classify('This ally has +1 / +1 for each card in your hand.').primitives
  end

  def test_replacement_effects_need_bespoke_support
    text = 'If an opposing ally would be destroyed by fatal damage, you may remove it from the game instead.'
    assert_equal :replacement, classify(text).kind
    assert_equal 3, RulesSurvey.tier([classify(text)])
  end

  def test_tiers_for_whole_cards
    cards = RulesSurvey.classify(CardReference.parse(SAMPLE))
    tier = ->(name) { cards.find { |c| c.entry.name == name }.tier }
    assert_equal 1, tier.call('Absolute Poise')
    assert_equal 1, tier.call('Abyss Walker’s Boots')
    assert_equal 1, tier.call('Abbie Whizzleblade')
    assert_equal 0, RulesSurvey.tier([])
  end

  def test_coverage_order_ends_with_every_expressible_card_covered
    entry = CardReference::Entry.new(header: 'X', name: 'X', type_line: 'Ability', body: 'Draw a card.')
    cards = RulesSurvey.classify([entry, entry, entry])
    order = RulesSurvey.coverage_order(cards)
    assert_equal [:draw, :'kind:oneshot_or_other'], order.map(&:first).sort_by(&:to_s)
    assert_equal 3, order.last.last
  end

  def test_csv_quotes_fields_that_need_it
    assert_equal '"a,b","say ""hi""",3', RulesSurvey.csv_row(['a,b', 'say "hi"', 3])
  end
end
