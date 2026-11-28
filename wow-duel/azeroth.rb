require 'json'
require 'csv'
require 'tempfile'
require 'fileutils'
require_relative 'duel'

module Azeroth
  ROOT = File.join(__dir__, 'scans', 'azeroth')
  CARDS = JSON.parse(File.read(File.join(__dir__, 'azeroth.json')))
  COMBAT_POWER_TESTS = %w[048 049 060 110 131 178 198 202 207 216 229 231 237 255 269 277 279 314 320 321 326 337].freeze
  ONGOING_TESTS = %w[021 043 046 064 073 074 085 095 115 119 121 129 211 239 271 291 293 295 302 303 322 329].freeze
  BATTLE_TESTS = %w[019 065 066 071 094 120 132 136 139 150 155 167 225 238 250 253 259 265 266 278 325 334].freeze
  TALENT_TESTS = %w[050 090 092 097 098 101 107 111 116 117 118 122 133 143 144 145 147 169 177 201 300 330].freeze
  CONTROL_TESTS = %w[058 061 063 067 070 081 088 100 104 124 126 127 227 245 282 287 294 296 305 309 317 338].freeze
  STARTERS = %w[warrax tazo grennan graccus].flat_map do |deck|
    hero, main = Duel.load_deck(File.join(__dir__, "#{deck}.json"))
    [hero, *main.uniq]
  end.freeze

  def self.rows
    CARDS.map do |card|
      id = format('%03d',card.fetch('number'))
      name = card.fetch('name')
      coverage = if COMBAT_POWER_TESTS.include?(id) || ONGOING_TESTS.include?(id) || BATTLE_TESTS.include?(id) || TALENT_TESTS.include?(id) || CONTROL_TESTS.include?(id)
                   'card interaction'
                 elsif STARTERS.include?(name)
                   'starter integration'
                 else
                   'no set-specific test'
                 end
      {number: id, name: name, playable: Duel::HEROES.include?(name) || Duel::CARDS.key?(name),
       test: coverage,
       image: File.file?(File.join(ROOT,"#{id}.jpg")) ? "/scans/azeroth/#{id}.jpg" : nil}
    end
  end

  def self.import(folder, destination = ROOT)
    raise ArgumentError, 'Supply a directory of numbered JPEG scans' unless File.directory?(folder)
    files = Dir.children(folder).filter_map do |name|
      match = /\A(?:azeroth[-_ ])?(\d{1,3})\.jpe?g\z/i.match(name)
      next unless match
      number = Integer(match[1],10)
      raise ArgumentError, "Invalid collector number: #{name}" unless (1..361).cover?(number)
      path = File.join(folder,name)
      bytes = File.binread(path)
      raise ArgumentError, "Expected JPEG: #{name}" unless bytes.start_with?("\xff\xd8\xff".b) && bytes.end_with?("\xff\xd9".b)
      [number,bytes]
    end
    raise ArgumentError, 'No numbered JPEGs found' if files.empty?
    raise ArgumentError, 'Duplicate collector number' unless files.map(&:first).uniq.size == files.size
    FileUtils.mkdir_p(destination)
    files.each do |number,bytes|
      Tempfile.create(['scan','.jpg'],destination) do |file|
        file.binmode
        file.write(bytes)
        file.close
        File.rename(file.path,File.join(destination,format('%03d.jpg',number)))
      end
    end
    files.size
  end
end

if $PROGRAM_NAME == __FILE__
  case ARGV.shift
  when 'import' then puts "Imported #{Azeroth.import(ARGV.fetch(0))} scans."
  when 'checklist'
    puts CSV.generate_line(%w[number name playable test image])
    Azeroth.rows.each { |row| puts CSV.generate_line(row.values) }
  else abort 'Use ruby azeroth.rb import FOLDER or ruby azeroth.rb checklist'
  end
end
