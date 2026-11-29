require 'socket'
require 'securerandom'
require 'io/console'
require 'timeout'
require_relative 'bot'

class Table
  def initialize(paths, bot: false, auto_pass: true, game: nil)
    @game = game || begin
      heroes, decks = paths.map { |path| Duel.load_deck(path) }.transpose
      Duel.new(decks, heroes: heroes)
    end
    @auto_pass = auto_pass
    @bot = bot
    @recent_actions=[]
    @lock = Mutex.new
  end

  def carry_equipment = @game.carry_equipment
  def restore_equipment(groups) = @game.restore_equipment(groups)

  def record_action(seat,move)
    phase=@game.phase
    @game.act(seat,move)
    @recent_actions << {seat:seat,phase:phase,move:move,revision:@game.revision}
    @recent_actions.shift if @recent_actions.length>32
  end

  def request(seat, move = nil, revision = nil)
    @lock.synchronize do
      if move
        raise ArgumentError, 'This turn has already changed' unless revision == @game.revision
        record_action(seat,move)
      end
      until @game.result
        actor = @game.actor
        options = @game.legal
        choice = if @auto_pass && options == ['pass']
                   'pass'
                 elsif @bot && actor == 1
                   Bot.choose(@game.view(actor), actor)
                 end
        break unless choice
        record_action(actor,choice)
      end
      recent=@recent_actions.map { |a| a[:seat]==seat ? a : a.merge(move:a[:move].split('|').first) }
      @game.view(seat).merge(seat:seat,recent_actions:recent)
    end
  end
end

module Terminal
  def self.describe(name)
    c = Duel::CARDS.fetch(name)
    info = if c['type'] == 'ally'
             "#{c['attack']}/#{c['health']} #{c['keywords'].join(' ')}"
           elsif c['type'] == 'armor'
             "armor, #{c['defense']} DEF"
           elsif c['effect']
             "#{c['type']}, #{c['effect']}"
           elsif c['type'] == 'weapon'
             "weapon, #{c['attack']} ATK, strike #{c['strike']}"
           elsif c['type'] == 'quest'
             "quest, draw #{c['draw']}"
           else
             "#{c['type']}, #{c['damage']} damage#{' to damaged targets' if name == 'Requite'}"
           end
    "#{name} (#{c['cost']}, #{info.strip})"
  end

  def self.play(fetch)
    last = nil
    loop do
      v = fetch.call(nil, nil)
      if v[:revision] != last
        last = v[:revision]
        puts "\nTurn #{v[:turn]} • #{v[:phase]} • You are P#{v[:seat]+1}"
        v[:players].each_with_index do |p,i|
          puts "P#{i+1} | resources #{p[:available]}/#{p[:resources]} ready | hand #{p[:hand]} | deck #{p[:deck]}"
          powers = case p[:field].first[:name]
                   when 'Blaine Roberts' then ['Destroy armor or item', 'Flip spent']
                   when 'Warrax' then ['Gain Protector', 'Flip spent']
                   when 'Ta’zo' then ['Deal 3 fire damage', 'Flip spent']
                   else ['Battle Cry available', 'Strength available', 'Strength spent']
                   end
          puts "  Hero power: #{powers[p[:power]]}" 
          puts "  Quests: #{p[:quests].join(', ')}" unless p[:quests].empty?
          (p[:weapons] + p[:armor] + Array(p[:items])).each { |w| puts "  #{w[:id]} #{describe(w[:name])} #{w[:ready] ? 'ready' : 'exhausted'}" }
          p[:field].each do |c|
            puts "  #{c[:id]} #{c[:name]}  #{c[:atk]}/#{c[:hp]-c[:damage]} HP remaining  #{c[:ready] ? 'ready' : 'exhausted'} #{c[:keys].join(' ')}"
          end
          puts "  Graveyard: #{p[:grave].join(', ')}" unless p[:grave].empty?
        end
        puts "Hand: " + v[:hand].tally.map { |n,k| "#{k}× #{describe(n)}" }.join(' • ')
        puts "Chain (top last): #{v[:chain].join(' / ')}" unless v[:chain].empty?
        puts v[:choice_prompt] if v[:choice_prompt]
        if v[:moves].any? { |m| m.match?(/R[12]-\d+/) }
          puts v.fetch(:resource_labels,{}).values
        end
        puts "Pending damage: #{v[:pending_damage].inspect}" if v[:pending_damage]
        puts "Combat: #{v[:combat].join(' → ')}" if v[:combat]
        puts v[:log].last(3)
        puts 'Waiting for your opponent…' if v[:moves].empty? && !v[:result]
      end
      return puts(v[:result]) if v[:result]
      if v[:moves].empty?
        sleep 0.7
        next
      end
      v[:moves].each_with_index { |m,i| puts "#{i+1}. #{m.tr('|',' ')}" }
      print '> '
      line = STDIN.gets
      return unless line
      choice = Integer(line.strip, exception: false)
      next unless choice && choice.between?(1, v[:moves].size)
      fetch.call(v[:moves][choice-1], last)
    end
  end
end

def serve(table, port)
  tokens = [SecureRandom.hex(24), SecureRandom.hex(24)]
  server = TCPServer.new('127.0.0.1', port)
  puts "Listening on 127.0.0.1:#{server.addr[1]}"
  tokens.each_with_index { |t,i| puts "Player #{i+1} seat key: #{t}" }
  STDOUT.flush
  loop do
    peer = server.accept
    begin
      line = Timeout.timeout(3) { peer.gets(8192) }
      raise ArgumentError unless line&.end_with?("\n")
      req = JSON.parse(line)
      seat = tokens.index(req.fetch('key'))
      raise ArgumentError, 'Unknown seat key' unless seat
      reply = table.request(seat, req['move'], req['revision'])
      Timeout.timeout(3) { peer.puts(JSON.generate(reply)) }
    rescue StandardError => e
      begin
        peer.puts(JSON.generate(error: e.is_a?(ArgumentError) ? e.message : 'Invalid request'))
      rescue IOError, SystemCallError
      end
    ensure
      peer.close
    end
  end
end

if $PROGRAM_NAME == __FILE__
  defaults = %w[vanguard sentinels].map { |n| File.join(__dir__, "#{n}.json") }
  mode = ARGV.shift || 'bot'
  port = Integer(ENV.fetch('DUEL_PORT', '4767'))
  case mode
  when 'bot', 'host'
    abort 'Supply zero, one or two deck files.' if ARGV.size > 2
    table = Table.new(ARGV + defaults.drop(ARGV.size), bot: mode == 'bot')
    if mode == 'host'
      serve(table, port)
    else
      Terminal.play(->(move, rev) { table.request(0, move, rev) })
    end
  when 'join'
    print 'Seat key: '
    key = (STDIN.tty? ? STDIN.noecho(&:gets) : STDIN.gets).to_s.strip
    puts
    Terminal.play(lambda do |move, rev|
      Socket.tcp('127.0.0.1', port, connect_timeout: 5) do |s|
        s.puts(JSON.generate(key: key, move: move, revision: rev))
        reply = JSON.parse(s.gets || raise(IOError, 'Host disconnected'), symbolize_names: true)
        abort(reply[:error]) if reply[:error]
        reply
      end
    end)
  else
    abort 'Use ruby play.rb bot, host or join'
  end
end
