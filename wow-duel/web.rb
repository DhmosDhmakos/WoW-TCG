$LOAD_PATH.unshift(File.join(__dir__, 'vendor', 'webrick', 'lib'))
require 'webrick'
require_relative 'play'
require_relative 'practice'
require_relative 'azeroth'
require_relative 'deck_collection'

class BrowserRoom
  DECKS = %w[warrax tazo grennan graccus elendril tinkers vanguard sentinels].freeze
  def initialize(deck_folder: ENV.fetch('DUEL_DECK_DIR') { File.join(Dir.home,'.wow-tcg','decks') })
    @collection=DeckCollection.new(DECKS,deck_folder)
    @mutex = Mutex.new
    @number = 0
  end

  def handle(seat, input)
    @mutex.synchronize do
      case input.fetch('action')
      when 'editor'
        return @collection.editor_data
      when 'validate deck'
        return {errors:Duel.deck_errors(input['hero'],input['cards'])}
      when 'save deck'
        return @collection.save(seat,input)
      when 'practice', 'restart practice'
        raise ArgumentError, 'Only the host can start practice' unless seat.zero?
        if input['action']=='restart practice'
          raise ArgumentError, 'Scenario has changed' unless @table && @scenario && input['match']==@number
          card,hero=@scenario.values_at(:card,:hero)
        else
          raise ArgumentError, 'A match is in progress' if @table && !@finished
          card,hero=input.values_at('card','hero')
        end
        game=PracticeDuel.new(card,hero)
        @table=Table.new([],bot:true,auto_pass:false,game:game)
        @scenario={card:card,hero:game.mine(0)[:hero][:name]}
        @mode,@finished,@names='bot',false,[]
        @deck_labels=[card+" practice","Practice opponent"]
        @number+=1
      when 'start'
        raise ArgumentError, 'Only the host can start the next match' unless seat.zero?
        raise ArgumentError, 'A match is in progress' if @table && !@finished
        names = input.fetch('decks')
        raise ArgumentError, 'Choose two decks' unless names.is_a?(Array) && names.size==2
        paths=names.map { |id| @collection.path(id) }
        mode = input.fetch('mode')
        raise ArgumentError, 'Choose an opponent' unless %w[bot friend].include?(mode)
        carry=@table&.carry_equipment if !@scenario && @finished && @mode==mode
        @table = Table.new(paths, bot: mode == 'bot', auto_pass: false)
        @scenario=nil
        @table.restore_equipment(carry) if carry
        @deck_labels=paths.map { |p| JSON.parse(File.read(p))['name'] }
        @mode, @names, @finished = mode, names, false
        @number += 1
      when 'leave'
        raise ArgumentError, 'Match has changed' unless @table && input['match']==@number
        raise ArgumentError, 'Bot controls this seat' if seat==1 && @mode=='bot'
        @table = nil
      when 'move'
        raise ArgumentError, 'Match has changed' unless @table && input['match'] == @number
        raise ArgumentError, 'Bot controls this seat' if seat == 1 && @mode == 'bot'
      when 'view'
      else raise ArgumentError, 'Unknown action'
      end
      return {lobby: true, seat: seat, saved_decks:@collection.saved(seat)} unless @table && (seat == 0 || @mode == 'friend')
      moving = input['action'] == 'move'
      view = @table.request(seat, moving ? input.fetch('move') : nil, input['revision'])
      @finished = !!view[:result]
      view.merge(scenario:@scenario,deck_labels:@deck_labels,saved_decks:(@collection.saved(seat) if @finished),match: @number, decks: @names, mode: @mode)
    end
  end
end

if $PROGRAM_NAME == __FILE__
  port = Integer(ENV.fetch('DUEL_WEB_PORT','4770'))
  keys = Array.new(2) { SecureRandom.hex(24) }
  room = BrowserRoom.new
  server = WEBrick::HTTPServer.new(BindAddress: '127.0.0.1', Port: port, AccessLog: [],
                                   Logger: WEBrick::Log.new($stderr, WEBrick::Log::WARN))
  assets = {'/' => ['ui/index.html','text/html'], '/table.css' => ['ui/table.css','text/css'],
            '/editor.css'=>['ui/editor.css','text/css'], '/editor.js'=>['ui/editor.js','text/javascript'],
            '/table.js' => ['ui/table.js','text/javascript'], '/cards.json' => ['cards.json','application/json']}
  server.mount_proc('/') do |req,res|
    res['Cache-Control'] = 'no-store'
    res['X-Content-Type-Options'] = 'nosniff'
    res['Referrer-Policy'] = 'no-referrer'
    res['Content-Security-Policy'] = "default-src 'self'; frame-ancestors 'none'; object-src 'none'; base-uri 'none'"
    if req.path == '/api' && req.request_method == 'POST'
      res['Content-Type'] = 'application/json'
      seat = keys.index(req['x-seat-key'])
      if seat.nil?
        res.status = 403
        res.body = JSON.generate(error: 'Open the seat link printed by the host.')
      else
        begin
          raw = req.body.to_s
          raise ArgumentError, 'Request too large' if raw.bytesize > 65536
          res.body = JSON.generate(room.handle(seat, JSON.parse(raw)))
        rescue IOError, ArgumentError, KeyError, TypeError, NoMethodError, JSON::ParserError => e
          res.status = 409
          res.body = JSON.generate(error: e.message)
        end
      end
    elsif req.request_method == 'GET' && req.path == '/set.json'
      res['Content-Type'] = 'application/json'
      res.body = JSON.generate(Azeroth.rows)
    elsif req.request_method == 'GET' && %r{\A/scans/(azeroth/\d{3}(?:-back)?|illidan/2(?:-back)?|timewalkers/1(?:-back)?)\.jpg\z} =~ req.path && File.file?(path = File.join(__dir__, "scans", "#{$1}.jpg"))
      res['Content-Type'] = 'image/jpeg'
      res['Cache-Control'] = 'private, max-age=300'
      res.body = File.binread(path)
    elsif req.request_method == 'GET' && assets.key?(req.path)
      path, type = assets.fetch(req.path)
      res['Content-Type'] = "#{type}; charset=utf-8"
      res.body = File.binread(File.join(__dir__, path))
    else
      res.status = 404
      res.body = 'Unknown route'
    end
  end
  keys.each_with_index do |key,i|
    puts "#{i.zero? ? 'Host' : 'Friend'}: http://127.0.0.1:#{server.config[:Port]}/#seat=#{key}"
  end
  $stdout.flush
  trap('INT') { server.shutdown }
  trap('TERM') { server.shutdown }
  server.start
end
