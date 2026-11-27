require 'minitest/autorun'
require 'open3'
require 'rbconfig'
require_relative 'play'

class NetworkTest < Minitest::Test
  def test_two_remote_seats_finish_a_match
    Open3.popen2e({'DUEL_PORT'=>'0'}, RbConfig.ruby, File.join(__dir__, 'play.rb'), 'host') do |stdin, output, process|
      begin
        Timeout.timeout(30) do
          port = Integer(output.readline.split(':').last)
          keys = 2.times.map { output.readline.split.last }
          request = lambda do |seat_key, move = nil, revision = nil|
            TCPSocket.open('127.0.0.1',port) do |s|
              s.puts(JSON.generate(key: seat_key, move: move, revision: revision))
              JSON.parse(s.readline, symbolize_names: true)
            end
          end
          assert request.call('invalid')[:error]
          v = request.call(keys.first)
          seat = v[:actor]
          view = request.call(keys[seat])
          assert request.call(keys[1-seat], view[:moves].first, view[:revision])[:error]
          until view[:result]
            actor = view[:actor]
            view = request.call(keys[actor]) if view[:seat] != actor
            move = Bot.choose(view, actor)
            previous = view[:revision]
            view = request.call(keys[actor],move,previous)
            refute view.key?(:error)
            assert request.call(keys[actor],move,previous)[:error]
          end
          assert_equal view[:result], request.call(keys[1-view[:seat]])[:result]
        end
      ensure
        Process.kill('TERM', process.pid) if process.alive?
      end
    end
  end
end
