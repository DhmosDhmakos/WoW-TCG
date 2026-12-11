$LOAD_PATH.unshift(File.join(__dir__, 'vendor', 'webrick', 'lib'))
require 'webrick'
require 'net/http'
require 'uri'
require_relative 'play'
require_relative 'practice'
require_relative 'multiplayer_tunnel'
require_relative 'azeroth'
require_relative 'dark_portal'
require_relative 'set_checklist'
require_relative 'deck_collection'

class BrowserRoom
  DECKS = DeckRules::STARTER_IDS
  def initialize(tunnel:nil, multiplayer:false, deck_folder: ENV.fetch('DUEL_DECK_DIR') { File.join(Dir.home,'.wow-tcg','decks') })
    @collection=DeckCollection.new(DECKS,deck_folder)
    @mutex = Mutex.new
    @number = 0
    @tunnel=tunnel
    @friend_lobby=multiplayer
    @choices=%w[warrax tazo]
    @ready=[false,false]
    @seen=[nil,nil]
  end

  def handle(seat, input)
    @mutex.synchronize do
      now=Process.clock_gettime(Process::CLOCK_MONOTONIC)
      @seen[seat]=now
      connected=@seen.map { |t| !!(t && now-t<12) }
      case input.fetch('action')
      when 'host multiplayer','practice lobby','open tunnel','choose deck','ready'
        raise ArgumentError,'A match is in progress' if @table && !@between
        case input['action']
        when 'host multiplayer','practice lobby','open tunnel'
          raise ArgumentError,'Only the host can change the room' unless seat.zero?
          @tunnel&.start if input['action']=='open tunnel'
          unless input['action']=='open tunnel'
            @friend_lobby=input['action']=='host multiplayer'
            @ready=[false,false]
          end
        when 'choose deck'
          raise ArgumentError,'Choose multiplayer first' unless @friend_lobby
          id=input.fetch('deck')
          @collection.path(id)
          if @choices[seat]!=id
            @choices[seat]=id
            @ready[seat]=false
          end
        when 'ready'
          raise ArgumentError,'Deck selection changed' unless @friend_lobby && input['deck']==@choices[seat]
          @ready[seat]=input['ready']==true
        end
      when 'rematch'
        raise ArgumentError,'Match has changed' unless @finished && @number==input['match'] && seat.zero?
        @between=true
        @ready=[false,false]
      when 'editor'
        return @collection.editor_data
      when 'validate deck'
        return {errors:Duel.deck_errors(input['hero'],input['cards'])}
      when 'delete deck'
        id=input.fetch('id')
        @collection.delete(seat,id,input['version'])
        @choices.each_index do |i|
          next unless @choices[i]==id
          @choices[i]=i.zero? ? 'warrax' : 'tazo'
          @ready[i]=false
        end
        return {saved_decks:@collection.saved(seat)}
      when 'save deck'
        saved=@collection.save(seat,input)
        @choices.each_index { |i| @ready[i]=false if @choices[i]==saved['id'] }
        return saved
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
        @between=false
        @number+=1
      when 'start'
        raise ArgumentError, 'Only the host can start the next match' unless seat.zero?
        raise ArgumentError, 'A match is in progress' if @table && !@finished
        if input['mode']=='friend'
          raise ArgumentError,'Both players must be connected and ready' unless @friend_lobby && @ready.all? && connected.all?
          names=@choices.dup
        else
          names=input.fetch('decks')
        end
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
        @between=false
        @ready=[false,false]
        @number += 1
      when 'leave'
        raise ArgumentError, 'Match has changed' unless @table && input['match']==@number
        raise ArgumentError, 'Bot controls this seat' if seat==1 && @mode=='bot'
        @table = nil
        @between=@finished=false
        @ready=[false,false]
      when 'move'
        raise ArgumentError, 'Match has changed' unless @table && input['match'] == @number
        raise ArgumentError, 'Bot controls this seat' if seat == 1 && @mode == 'bot'
      when 'view'
      else raise ArgumentError, 'Unknown action'
      end
      if @between || !@table || (seat==1 && @mode!='friend')
        return {lobby:true,seat:seat,saved_decks:@collection.saved(seat),friend_lobby:@friend_lobby,
          choices:@choices.dup,ready:@ready.dup,connected:connected,tunnel:(@tunnel&.view if seat.zero?)}
      end
      moving = input['action'] == 'move'
      view = @table.request(seat, moving ? input.fetch('move') : nil, input['revision'])
      @finished = !!view[:result]
      view.merge(connected:connected,scenario:@scenario,deck_labels:@deck_labels,saved_decks:(@collection.saved(seat) if @finished),match: @number, decks: @names, mode: @mode)
    end
  end
end

if $PROGRAM_NAME == __FILE__
  port = Integer(ENV.fetch('DUEL_WEB_PORT','4770'))
  keys = Array.new(2) { SecureRandom.hex(24) }
  server = WEBrick::HTTPServer.new(BindAddress: '127.0.0.1', Port: port, AccessLog: [],
                                   Logger: WEBrick::Log.new($stderr, WEBrick::Log::WARN))
  launch=ARGV.include?('--multiplayer')
  tunnel=MultiplayerTunnel.new(server.config[:Port],keys[1])
  room=BrowserRoom.new(tunnel:tunnel,multiplayer:launch)
  assets = {'/' => ['ui/index.html','text/html'], '/table.css' => ['ui/table.css','text/css'],
            '/fonts/young-serif.woff'=>['ui/fonts/young-serif.woff','font/woff'],
            '/fonts/barlow-condensed.woff'=>['ui/fonts/barlow-condensed.woff','font/woff'],
            '/fonts/barlow-condensed-bold.woff'=>['ui/fonts/barlow-condensed-bold.woff','font/woff'],
            '/menu.css'=>['ui/menu.css','text/css'], '/vellum.webp'=>['ui/vellum.webp','image/webp'], '/slate.webp'=>['ui/slate.webp','image/webp'], '/highlands.webp'=>['ui/highlands.webp','image/webp'],
            '/editor.css'=>['ui/editor.css','text/css'], '/editor.js'=>['ui/editor.js','text/javascript'],
            '/table.js' => ['ui/table.js','text/javascript']}
  outland_scan_cache = {}
  outland_scan_lock = Mutex.new
  server.mount_proc('/') do |req,res|
    res['Cache-Control'] = 'no-store'
    res['X-Content-Type-Options'] = 'nosniff'
    res['Referrer-Policy'] = 'no-referrer'
    res['Content-Security-Policy'] = "default-src 'self'; img-src 'self' https://wowcards.info/scans/outland/en/; frame-ancestors 'none'; object-src 'none'; base-uri 'none'"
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
    elsif req.request_method == 'GET' && req.path == '/cards.json'
      res['Content-Type'] = 'application/json'
      res.body = JSON.generate(Duel::CARDS)
    elsif req.request_method == 'GET' && req.path == '/checklist.json'
      res['Content-Type'] = 'application/json'
      res.body = JSON.generate(SetChecklist.rows)
    elsif req.request_method == 'GET' && req.path == '/set.json'
      res['Content-Type'] = 'application/json'
      res.body = JSON.generate(Azeroth.rows.map { |row| row.merge(set: 'azeroth') } + DarkPortal.rows + SetChecklist.rows.select { |row| row[:set]=='outland' })
    elsif req.request_method == 'GET' && %r{\A/scans/outland/(\d{1,3})\.jpg\z} =~ req.path
      number = $1.to_i
      if number.between?(1,246)
        image = outland_scan_lock.synchronize { outland_scan_cache[number] }
        unless image
          begin
            uri = URI("https://wowcards.info/scans/outland/en/#{number}.jpg")
            response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 3, read_timeout: 8) do |http|
              http.get(uri.request_uri)
            end
            image = response.body if response.is_a?(Net::HTTPSuccess) && response['content-type'].to_s.start_with?('image/jpeg')
            outland_scan_lock.synchronize { outland_scan_cache[number] = image if image }
          rescue StandardError
            image = nil
          end
        end
        if image
          res['Content-Type'] = 'image/jpeg'
          res['Cache-Control'] = 'private, max-age=86400'
          res.body = image
        else
          res.status = 502
          res.body = 'Card image is temporarily unavailable.'
        end
      else
        res.status = 404
        res.body = 'Card image not found.'
      end
    elsif req.request_method == 'GET' && %r{\A/scans/(azeroth/\d{3}(?:-back)?|dark-portal/\d{3}(?:-back)?|other/[a-z0-9]+|illidan/2(?:-back)?|timewalkers/1(?:-back)?)\.jpg\z} =~ req.path && File.file?(path = File.join(__dir__, "scans", "#{$1}.jpg"))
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
  if launch
    tunnel.start
    url="http://127.0.0.1:#{server.config[:Port]}/#seat=#{keys[0]}"
    opener=if Gem.win_platform?
             ['rundll32','url.dll,FileProtocolHandler']
           elsif RUBY_PLATFORM.include?('darwin')
             ['open']
           else
             ['xdg-open']
           end
    begin
      Process.detach(Process.spawn(*opener,url,out:File::NULL,err:File::NULL))
    rescue SystemCallError
      puts 'Open the Host link above in your browser.'
    end
  end
  begin
    server.start
  ensure
    tunnel.close
  end
end
