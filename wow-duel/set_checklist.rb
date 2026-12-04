require_relative 'card_reference'
require_relative 'azeroth'
require_relative 'dark_portal'

module SetChecklist
  SOURCE = File.join(__dir__, 'reference', 'cards.txt')
  TITLES = {
    'azeroth'=>'Heroes of Azeroth', 'dark-portal'=>'Through the Dark Portal',
    'outland'=>'Fires of Outland', 'legion'=>'March of the Legion',
    'betrayer'=>'Servants of the Betrayer', 'illidan'=>'The Hunt for Illidan',
    'drums'=>'Drums of War', 'gladiators'=>'Blood of Gladiators', 'honor'=>'Fields of Honor',
    'scourgewar'=>'Scourgewar', 'elements'=>'War of the Elements',
    'twilight'=>'Twilight of the Dragons', 'throne'=>'Throne of the Tides',
    'crown'=>'Crown of the Heavens', 'tomb'=>'Tomb of the Forgotten',
    'ancients'=>'War of the Ancients', 'betrayal'=>'Betrayal of the Guardian',
    'reign'=>'Reign of Fire'
  }.freeze

  module_function

  def normalized(name)
    name.unicode_normalize(:nfkc).tr("‘’“”", %q{''""}).downcase.strip
  end

  def printings(text)
    text.gsub(/\b(Caverns Tresure|Cavers Treasure)\b/, 'Caverns Treasure')
        .gsub(/\b(Timewalkers|Reign)(?=\s*\d)/, '\1-')
        .split(/,|(?<=\d[CUERL])\s+(?=[A-Z][a-z])/)
        .filter_map do |segment|
      match=segment.strip.match(/\A([[:alpha:]][[:alnum:] .’']*?)\s*[-—]\s*(\w*\d\w*(?: EA)?)\z/i)
      if match
        set,number=match.captures
      elsif segment.strip.match?(/\ABlizzCon\s+\d{4}[A-Z]?\z/i)
        set,number='BlizzCon',segment[/\d{4}/]
      else
        next
      end
      slug=set.downcase.gsub(/[^a-z0-9]+/, '-')
      number=number.upcase
      number=number.sub(/\A(\d+)[CUERL]\z/, '\1')
      number=format('%03d',number.to_i) if number.match?(/\A\d{1,3}\z/)
      [slug,TITLES.fetch(slug,set),number]
    end
  end

  def rows
    @rows ||= build(File.read(SOURCE, encoding:'UTF-8'))
  end

  def build(text)
    curated=Azeroth.rows.map { |row| row.merge(set:'azeroth') }+DarkPortal.rows
    outland = JSON.parse(File.read(File.join(__dir__, 'outland.json')))
    playable_names = (Duel::CARDS.keys + Duel::HEROES).to_h { |name| [normalized(name), name] }
    outland.each do |card|
      number, name = card.values_at('number', 'name')
      name = playable_names.fetch(normalized(name), name)
      curated << {set: 'outland', number: format('%03d', number), name: name,
                  playable: Duel::CARDS.key?(name) || Duel::HEROES.include?(name),
                  image: "https://wowcards.info/scans/outland/en/#{number}.jpg"}
    end
    cards=Duel::CARDS.reject { |_,card| card['token'] }
    names=(cards.keys+Duel::HEROES).to_h { |name| [normalized(name),name] }
    catalog_prints=cards.each_with_object({}) do |(name,card),prints|
      printings(card['printing'].to_s).each { |set,_,number| prints[[set,number]]=name }
    end
    rows={}
    curated_sets=curated.map { |row| row[:set] }.uniq
    # A handful of parenthesis characters were misread by the reference OCR.
    repaired=text.gsub(/\[([[:alpha:]][^\[\]\n]*(?:-|—)\s*\d+[A-Z]*)\)/, '(\1)')
                 .gsub(/\(([^()\n]*(?:-|—)\s*\d+[A-Z]*)\]\s*$/, '(\1)')
    CardReference.parse(repaired).each do |entry|
      match=entry.header.match(/\A(.{1,250}?)\s*\(([^()]{1,450})\)\s*\z/)
      next unless match
      name=match[1].sub(/,\s*(?:\d+(?:\+X)?|X|Alliance|Horde|Neutral)(?:,.*)?\z/, '').strip
      printings(match[2]).each do |set,title,number|
        next if curated_sets.include?(set)
        canonical=names[normalized(name)]
        by_print=catalog_prints[[set,number]]
        canonical ||= by_print if by_print && normalized(by_print)==normalized(entry.name)
        image=cards.dig(canonical,'image')
        image||={'Anduin Lothar'=>'/scans/timewalkers/1.jpg','Blaine Roberts'=>'/scans/illidan/2.jpg'}[canonical]
        rows[[set,number,normalized(canonical || name)]]={set:set,title:title,number:number,name:canonical || name,playable:!!canonical,image:image}
      end
    end
    curated.each do |row|
      rows[[row[:set],row[:number]]]=row.merge(title:TITLES.fetch(row[:set]))
    end
    regular_names=rows.values.reject { |row| row[:set].end_with?('-loot') }
                      .to_h { |row| [normalized(row[:name]),true] }
    rows.values.reject { |row| row[:set].end_with?('-loot') && regular_names.key?(normalized(row[:name])) }
        .sort_by { |row| [row[:title].downcase,row[:number].to_i,row[:number],row[:name]] }
  end
end
