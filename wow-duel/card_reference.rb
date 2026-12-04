# Split the text extracted from the Official Card Reference PDF into one entry
# per printed card. No runtime dependency.
#
# The extract has no machine-readable structure, so entries are located by their
# type line ("Ally—Human Warrior, 1 [Melee] / 3 Health") and the header (name,
# cost, faction, printings) that precedes it. Printings may wrap onto several
# lines, so the header is found by walking back until the parentheses balance.
module CardReference
  Entry = Struct.new(:header, :name, :type_line, :body, keyword_init: true)

  NOISE = /\A(?:WoW TCG OCR\b.*|World of Warcraft Trading Card Game Official Card Reference|Updated July 23.*)?\z/
  TYPE = /\A(?:[A-Z][a-z]+ ){0,2}(?:Master )?(?:Ally|Hero|Equipment|Ability|Quest|Location)(?:—|\s|\z|,)/
  # A type line can wrap (for example "[MELEE] / 5 Health" on the next line).
  # These markers say the line is complete. Leftover stat text at the start of
  # the body is removed later, in RulesSurvey.split_paragraphs.
  TYPE_COMPLETE = /Health\b|Strike\b|\bDEF\b|\(\d\)\s*\z|\ALocation\b|\AQuest|Ability|Item|—/
  PRINTINGS = /\([^()]*\d+[A-Za-z]*(?:,|\))/

  module_function

  def lines(text)
    text.each_line.map(&:chomp).reject { |line| line.strip.match?(NOISE) }
  end

  def header_start(all, type_index)
    j = type_index - 1
    text = all[j]
    while text.count(')') > text.count('(') && j > 0
      j -= 1
      text = "#{all[j]} #{text}"
    end
    # Printings that wrap onto a line of their own start with "(".
    while text.lstrip.start_with?('(') && j > 0
      j -= 1
      text = "#{all[j]} #{text}"
    end
    j
  end

  def parse(text)
    all = lines(text)
    starts = []
    all.each_index do |i|
      next if i.zero? || !TYPE.match?(all[i])
      next unless all[i - 1].rstrip.end_with?(')')
      start = header_start(all, i)
      starts << [start, i] if all[start...i].join(' ').match?(PRINTINGS)
    end
    starts.sort!
    starts.each_with_index.map do |(start, type_index), k|
      finish = k + 1 < starts.size ? starts[k + 1][0] : all.size
      build(all, start, type_index, finish)
    end
  end

  def build(all, start, type_index, finish)
    header = all[start...type_index].join(' ').gsub('- ', '-')
    last = type_index
    type_line = all[last]
    while last + 1 < finish && !type_line.match?(TYPE_COMPLETE) && last - type_index < 3
      last += 1
      type_line = "#{type_line} #{all[last]}"
    end
    body = all[(last + 1)...finish].join(' ').strip
    name = (header.include?(',') ? header.split(',').first : header.split(' (').first).strip
    Entry.new(header: header, name: name, type_line: type_line.strip, body: body)
  end
end
