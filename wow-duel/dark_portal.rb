require_relative 'duel'

module DarkPortal
  CHECKLIST = JSON.parse(File.read(File.join(__dir__, 'dark_portal.json'))).freeze

  def self.rows
    @rows ||= begin
      playable = Duel::CARDS.each_with_object({}) do |(name,card),numbers|
        printing = card['printing'].to_s.match(/Dark Portal-(\d+)/)
        numbers[printing[1].to_i] = name if printing
      end
      CHECKLIST.map do |card|
        n = card.fetch('number')
        number = format('%03d',n)
        local = "/scans/dark-portal/#{number}.jpg"
        image = File.file?(File.join(__dir__,local)) ? local : "https://wowcards.info/scans/dark-portal/en/#{n}.jpg"
        {set:'dark-portal',number:number,name:playable.fetch(n,card.fetch('name')),playable:playable.key?(n) || Duel::HEROES.include?(card.fetch('name')),image:image}
      end
    end
  end
end
