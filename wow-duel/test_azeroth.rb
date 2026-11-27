require 'minitest/autorun'
require 'tmpdir'
require_relative 'azeroth'
require_relative 'bot'

class AzerothTest < Minitest::Test
  def decks
    %w[warrax tazo].map { |n| Duel.load_deck(File.join(__dir__, "#{n}.json")) }
  end

  def test_collection_and_matchups
    rows = Azeroth.rows
    assert_equal (1..361).to_a, rows.map { |r| r[:number].to_i }
    assert_equal 361,rows.map { |r| r[:name] }.uniq.size
    assert rows.all? { |row| row[:image] }
    decks.each do |hero, cards|
      assert_equal 60,cards.size
      ([hero]+cards.uniq).each { |n| assert rows.any? { |r| r[:name]==n && r[:playable] } }
    end
    [decks,decks.reverse].each do |pair|
      heroes,lists = pair.transpose
      25.times do |seed|
        game = Duel.new(lists,heroes: heroes,rng: Random.new(seed))
        until game.result
          actor = game.actor
          game.act(actor,Bot.choose(game.view(actor),actor))
          flunk 'Stalled game' if game.revision > 10000
        end
        assert_match(/wins/,game.result)
      end
    end
  end

  def test_hero_timing_and_expiry
    heroes, lists = decks.transpose
    g = Duel.new(lists, heroes: heroes)
    g.act(g.actor,g.actor.zero? ? 'first' : 'second')
    2.times { g.act(g.actor,'keep') }
    2.times { |i| g.mine(i)[:resources].concat(['Quick Strike']*4) }
    g.act(0,'Warrax flip')
    g.act(0,'pass')
    refute g.legal.any? { |m| m.start_with?('Ta’zo flip') }
    g.act(1,'pass')
    assert_includes g.find('H1')[:keys],'Protector'
    g.act(g.actor,'pass') until g.turn == 2
    refute_includes g.find('H1')[:keys],'Protector'
    g.act(1,'Ta’zo flip|H1')
    2.times { g.act(g.actor,'pass') }
    assert_equal 3,g.find('H1')[:damage]
    assert_equal 25,g.find('H2')[:hp]
  end

  def test_exhaustion_interrupts_combat_proposal
    heroes, lists = decks.transpose
    g = Duel.new(lists, heroes: heroes)
    g.act(g.actor,g.actor.zero? ? 'first' : 'second')
    2.times { g.act(g.actor,'keep') }
    2.times { g.act(g.actor,'pass') }
    g.mine(1)[:resources].concat(['Quick Strike']*2)
    g.mine(1)[:hand] << 'Exhaustion'
    ally = {id: 'A1',name: 'Kor Cindervein',atk: 3,hp: 3,keys: [],ready: true,damage: 0,born: 0}
    g.mine(0)[:allies] << ally
    g.act(0,'attack|A1|H2')
    g.act(0,'pass')
    g.act(1,'play|Exhaustion|A1')
    4.times { g.act(g.actor,'pass') }
    refute ally[:ready]
    assert_equal :action,g.phase
    assert_nil g.view(0)[:combat]
  end

  def test_jpeg_import
    Dir.mktmpdir do |src|
      Dir.mktmpdir do |dest|
        FileUtils.cp(File.join(Azeroth::ROOT,'008.jpg'),File.join(src,'Azeroth-8.jpeg'))
        assert_equal 1,Azeroth.import(src,dest)
        assert File.exist?(File.join(dest,'008.jpg'))
        File.write(File.join(src,'008.jpg'),'invalid')
        assert_raises(ArgumentError) { Azeroth.import(src,dest) }
      end
    end
  end
end
