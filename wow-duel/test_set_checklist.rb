require 'minitest/autorun'
require_relative 'set_checklist'

class SetChecklistTest < Minitest::Test
  def test_reference_includes_pending_cards_and_playable_reprints
    rows=SetChecklist.rows
    assert rows.any? { |row| row[:set]=='outland' && !row[:playable] }
    assert rows.any? { |row| row[:set]=='molten-core' && row[:name]=='Benediction' && row[:playable] }
    assert_operator rows.map { |row| row[:set] }.uniq.size, :>, 100

    supported=Duel::CARDS.reject { |_,card| card['token'] }.keys+Duel::HEROES
    assert_empty supported-rows.select { |row| row[:playable] }.map { |row| row[:name] }
  end

  def test_curated_sets_keep_their_collector_numbers_and_art
    {'azeroth'=>361,'dark-portal'=>319}.each do |set,count|
      rows=SetChecklist.rows.select { |row| row[:set]==set }
      assert_equal (1..count).to_a,rows.map { |row| row[:number].to_i }
      assert rows.all? { |row| row[:playable] && row[:image] }
    end
  end
end
