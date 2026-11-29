require 'minitest/autorun'
require 'tmpdir'
require_relative 'web'

class DeckEditorTest < Minitest::Test
  def test_constructed_rules
    unlimited={'Ironforge Guards'=>60}
    assert_empty Duel.deck_errors('Warrax',unlimited)
    assert Duel.deck_errors('Warrax',{'Ironforge Guards'=>59}).any? { |e| e.include?('1 more') }
    assert Duel.deck_errors('Warrax',unlimited.merge('Apprentice Teep'=>5)).any? { |e| e.include?('maximum 4') }
    ['Sheep','Warrax','Missing card','Fireball','Orgrimmar Grunts','Mortal Strike'].each do |name|
      refute_empty Duel.deck_errors('Warrax',unlimited.merge(name=>1)),name
    end
    assert_empty Duel.deck_errors('Anduin Lothar',unlimited.merge('Mortal Strike'=>1))
    refute_empty Duel.deck_errors('Anduin Lothar',unlimited.merge('Last Stand'=>1,'Mortal Strike'=>1))
    assert_empty Duel.deck_errors('Ta’zo',{'Orgrimmar Grunts'=>60,'Pyroblast'=>4})
    refute_empty Duel.deck_errors('Litori Frostburn',unlimited.merge('Pyroblast'=>1))
    refute_empty Duel.deck_errors('Warrax',unlimited.merge('Apprentice Teep'=>-1))
  end

  def test_saved_deck_is_validated_private_and_playable_after_restart
    Dir.mktmpdir do |folder|
      room=BrowserRoom.new(deck_folder:folder)
      payload={'action'=>'save deck','name'=>'My guards','hero'=>'Warrax','cards'=>{'Ironforge Guards'=>60}}
      assert_raises(ArgumentError) {room.handle(1,payload.merge('hero'=>'Ta’zo'))}
      saved=room.handle(1,payload)
      room=BrowserRoom.new(deck_folder:folder)
      host=room.handle(0,{'action'=>'view'})[:saved_decks].first
      assert_equal saved['id'],host['id']
      refute host.key?('cards')
      assert_equal payload['cards'],room.handle(1,{'action'=>'view'})[:saved_decks].first['cards']
      update=payload.merge('id'=>saved['id'],'version'=>1,'name'=>'Renamed')
      assert_raises(ArgumentError) { room.handle(0,update) }
      assert_equal 2,room.handle(1,update)['version']
      assert_raises(ArgumentError) { room.handle(1,update) }
      start={'action'=>'start','mode'=>'friend','decks'=>['warrax',saved['id']]}
      assert_raises(ArgumentError) { room.handle(0,start.merge('decks'=>['../cards','tazo'])) }
      room.handle(0,{'action'=>'host multiplayer'})
      room.handle(1,{'action'=>'choose deck','deck'=>saved['id']})
      room.handle(0,{'action'=>'ready','deck'=>'warrax','ready'=>true})
      assert_raises(ArgumentError) { room.handle(0,start) }
      room.handle(1,{'action'=>'ready','deck'=>saved['id'],'ready'=>true})
      room.handle(0,start.merge('decks'=>['tazo','tazo']))
      view=room.handle(1,{'action'=>'view'})
      assert_equal 'Renamed',view[:deck_labels][1]
      assert_equal 'Warrax',view[:players][1][:field].first[:name]
    end
  end
end
