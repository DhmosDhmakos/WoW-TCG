require 'minitest/autorun'
require_relative 'web'

class TestPractice < Minitest::Test
  def test_every_catalog_card_can_be_played_or_tested_at_its_trigger
    Duel::CARDS.each do |name,card|
      next if card['token']
      game=PracticeDuel.new(name,nil)
      if name=='Searing Totem'
        assert_includes game.legal,'choose effect|H2'
      else
        assert game.legal.any? { |m| op,source=m.split('|'); ['play','place quest'].include?(op) && source==name },name
      end
    end
  end

  def test_restart_restores_target_choice_and_rejects_old_moves
    room=BrowserRoom.new
    initial=room.handle(0,{'action'=>'practice','card'=>'Searing Totem'})
    players=JSON.generate(initial[:players])
    target={'action'=>'move','move'=>'choose effect|H2','match'=>initial[:match],'revision'=>initial[:revision]}
    chosen=room.handle(0,target)
    assert_equal ['H2'],chosen[:links].last[:targets]
    assert_equal 'Searing Totem',chosen[:players][0][:field].find { |a| a[:id]==chosen[:links].last[:source] }[:name]
    restarted=room.handle(0,{'action'=>'restart practice','match'=>initial[:match]})
    assert_equal players,JSON.generate(restarted[:players])
    assert_equal initial[:moves],restarted[:moves]
    assert_raises(ArgumentError) { room.handle(0,target) }
  end

  def test_chain_lightning_order_is_visible_to_both_seats
    g=PracticeDuel.new('Chain Lightning',nil)
    ids=['H2',g.mine(1)[:allies].first[:id],'H1']
    g.act(0,"play|Chain Lightning|#{ids.join(':')}")
    2.times do |seat|
      view=g.view(seat)
      assert_equal ids,view[:links].last[:targets]
      assert_includes view[:log].last,'Chain Lightning'
      refute_match(/\b[AH]\d+\b/,view[:log].last)
    end
  end
end
