require 'open3'

class MultiplayerTunnel
  def initialize(port,guest_key)
    @port,@guest_key=port,guest_key
    @lock=Mutex.new
    @status='offline'
  end

  def start
    @lock.synchronize do
      return if @worker&.alive?
      @status,@invite='starting',nil
      @worker=Thread.new do
        begin
          Open3.popen2e('cloudflared','tunnel','--url',"http://127.0.0.1:#{@port}") do |stdin,out,child|
            stdin.close
            @lock.synchronize { @pid=child.pid; Process.kill('TERM',@pid) if @closing }
            out.each_line do |line|
              url=line[%r{https://[a-z0-9-]+\.trycloudflare\.com\b}i]
              @lock.synchronize { @status,@invite='online',"#{url}/#seat=#{@guest_key}" } if url
            end
          end
          message='Tunnel stopped. Start it again to get a new invite.'
        rescue Errno::ENOENT
          message='Could not find cloudflared. Install it or add it to PATH, then retry.'
        rescue SystemCallError, IOError => e
          message="Could not start the tunnel (#{e.class})."
        ensure
          @lock.synchronize { @status,@invite,@pid=message,nil,nil }
        end
      end
    end
  end

  def view
    @lock.synchronize { {status:@status,invite:@invite} }
  end

  def close
    @lock.synchronize do
      @closing=true
      Process.kill('TERM',@pid) if @pid
    rescue Errno::ESRCH
    end
    @worker&.join(3)
  end
end
