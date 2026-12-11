require 'minitest/autorun'
require_relative 'set_checklist'

class SetChecklistTest < Minitest::Test
  def test_reference_includes_pending_cards_and_playable_reprints
    rows=SetChecklist.rows
    outland=rows.select { |row| row[:set]=='outland' }
    assert_equal (1..246).to_a,outland.map { |row| row[:number].to_i }
    assert outland.all? { |row| row[:playable] }
    assert rows.any? { |row| row[:set]=='molten-core' && row[:name]=='Benediction' && row[:playable] }
    assert_operator rows.map { |row| row[:set] }.uniq.size, :>=, 90

    supported=Duel::CARDS.reject { |_,card| card['token'] }.keys+Duel::HEROES
    assert_empty supported-rows.select { |row| row[:playable] }.map { |row| row[:name] }
  end

  def test_loot_reprints_are_omitted_but_loot_only_entries_are_kept
    text=<<~CARDS
      Example Reprint, 2 (Example-1C, Example Loot-1L)
      Ability
      Draw a card.
      Example Exclusive, 1 (Example Loot-2L)
      Ability
      Draw a card.
    CARDS
    rows=SetChecklist.build(text)
    assert_equal ['Example Reprint'], rows.select { |row| row[:set]=='example' }.map { |row| row[:name] }
    assert_equal ['Example Exclusive'], rows.select { |row| row[:set]=='example-loot' }.map { |row| row[:name] }
  end

  def test_curated_sets_keep_their_collector_numbers_and_art
    {'azeroth'=>361,'dark-portal'=>319}.each do |set,count|
      rows=SetChecklist.rows.select { |row| row[:set]==set }
      assert_equal (1..count).to_a,rows.map { |row| row[:number].to_i }
      assert rows.all? { |row| row[:playable] && row[:image] }
    end
  end
end
