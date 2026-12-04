require 'json'
require_relative 'card_reference'

# Survey the printed rules text so implementation can be planned by mechanic
# instead of card by card. The classification is heuristic (regular expressions
# over OCR text): use it to prioritise and batch, never as a rules source.
# Generating the survey leaves the live catalog and the engine unchanged.
#
#   ruby rules_survey.rb summary      # counts by ability kind, primitive, event, tier
#   ruby rules_survey.rb coverage     # building blocks ranked by cards they unlock
#   ruby rules_survey.rb csv > survey.csv
module RulesSurvey
  Paragraph = Struct.new(:text, :kind, :normalized, :primitives, :events, :scales, :condition, keyword_init: true)
  Card = Struct.new(:entry, :paragraphs, :tier, keyword_init: true)
  Vocabulary = Struct.new(:keywords, :patterns, keyword_init: true)

  # Paragraph kinds that are not rules powers: keywords, deck-construction
  # restrictions (Talents, Reputations, Hero Required) and quest costs.
  SKIPPED = %i[keyword deck_restriction quest_cost].freeze
  # Primitives that usually need bespoke engine support. A card using one is tier 3.
  HEAVY = %i[control transform copy random replacement_instead win_lose extra_turn choose counter].freeze

  SELF_REFERENCE = /\b[Tt]his (?:ally|equipment|weapon|armor|item|ability|quest|location|hero|card)\b/
  REMINDER = /\((?![\dX]\))[^()]{12,}\)/
  KEYWORD_LIST = /\A[A-Z][A-Za-z\-]+(?: \d+| X)?(?:, [A-Z][A-Za-z\-]+(?: \d+| X)?)*\z/
  STAT_PREFIX = %r{\A(?:\(\d\),\s*)?(?:[^.<>]{0,40}?/\s*\d+\s*)?\[?Health\]?}
  DECK_RESTRICTION = /(?:Talent|Reputation)\s*(?:\(.*\))?\s*\z|Hero Required|\ATraitor cards|\ALoyal cards|Traitor Hero|Loyal Hero|\AUnique\b|\ALimit \d/i
  QUEST_COST = /\A(?:(?:Pay|On your turn: Pay|If .{0,80}: Pay) \(\d+\) to complete THIS\.?|.*to complete this quest\.?)\z/
  SCALING = /for each|equal to|where X|X is|\bX\b/
  CONDITION = /\A(?:[^.]*?\b)?if\b|\bunless\b|\bwhile\b|\bas long as\b/i

  EVENTS = [
    [:enters_play, /enters? play|put into play|is put into play/i],
    [:leaves_play, /leaves? play|is destroyed|dies|destroyed/i],
    [:start_turn, /start of (?:your|each|the|that|every|an|a)?\s*\w*\s*turn|beginning of/i],
    [:end_turn, /end of (?:your|each|the|that|every|an|a)?\s*\w*\s*turn|end of this turn|at end of/i],
    [:attacks, /\battacks?\b|\battacking\b/i],
    [:defends, /\bdefends?\b|\bdefending\b|\bis attacked\b/i],
    [:deals_damage, /deals? .{0,30}damage|dealt .{0,20}damage|is dealt|are dealt|takes? damage/i],
    [:plays_card, /you play|plays? an? |is played|when you play|you cast/i],
    [:draws, /you draw|draws? a card/i],
    [:heals, /is healed|heals? damage/i],
    [:quest_complete, /complete(?:s|d)? (?:a|this|target)? ?quest|quest .{0,15}complet/i],
    [:equip, /equipment enters|you equip|equip /i]
  ].freeze

  module_function

  def strip_reminders(text) = text.gsub(REMINDER, '')

  def split_paragraphs(body)
    body = body.sub(Regexp.new(STAT_PREFIX.source + '\s*', Regexp::IGNORECASE), '') if body.match?(STAT_PREFIX)
    body.split(/\s*<p>\s*/).map(&:strip).reject { |p| p.empty? || p.match?(/\A\(.*\)\z/) }
  end

  def self_name(name) = name.split(',').first.to_s

  # Replace the card's own name, numbers and damage types so similar texts compare equal.
  def normalize(paragraph, name)
    text = strip_reminders(paragraph)
    first = self_name(name)
    text = text.gsub(first, 'THIS') unless first.empty?
    text = text.gsub(SELF_REFERENCE, 'THIS')
    text = text.gsub(/\[(?:Fire|Frost|Nature|Arcane|Shadow|Holy|Melee|Ranged)\]/i, '[S]')
    text = text.gsub(/\b(?:fire|frost|nature|arcane|shadow|holy|melee|ranged) damage/i, 'S damage')
    text.gsub(/\b\d+\b/, 'N').gsub(/\s+/, ' ')
  end

  # Keywords are the single words that stand alone as a paragraph ("Protector",
  # "Elusive, Ferocity") often enough to be real mechanics.
  def keywords(entries)
    counts = Hash.new(0)
    entries.each do |entry|
      split_paragraphs(entry.body).each do |paragraph|
        text = strip_reminders(paragraph).strip
        next unless text.size < 60 && text.match?(KEYWORD_LIST)
        text.split(', ').each { |word| counts[word.sub(/ (?:\d+|X)\z/, '')] += 1 }
      end
    end
    counts.select { |_, n| n >= 5 }.keys - %w[Health]
  end

  def vocabulary(keywords)
    grant = if keywords.empty?
              /(?!)/
            else
              Regexp.new("\\b(?:has|have|gains?|with|gets?) (?:#{keywords.map { |k| Regexp.escape(k) }.join('|')})\\b", Regexp::IGNORECASE)
            end
    patterns = [
      [:damage, /\bdeals? (?:(?:N|X|that much|\d+)\s*)?(?:\[S\] |S |\w+ )?damage|puts? (?:N|X) damage on|\bdeals? damage|damage equal to|\bdeal (?:N|X)/i],
      [:heal, /\bheals?\b/i],
      [:draw, /\bdraws?\b/i],
      [:discard, /\bdiscards?\b/i],
      [:destroy, /\bdestroys?\b/i],
      [:exhaust, /\bexhausts?\b|\bturns? .{0,25}face down/i],
      [:ready, /\bready\b|\breadies\b/i],
      [:bounce, /(?:into|to) (?:its|their|his|her) owner.s hand|return .{0,30} to .{0,15}hand|into your hand|return it to/i],
      [:token, /token/i],
      [:put_into_play, /into play/i],
      [:reveal_search, /\breveal\b|\blook at\b|\bsearch\b|top (?:N|X|\w+) cards?/i],
      [:shuffle, /\bshuffle/i],
      [:stat_mod, %r{[+-](?:N|X)(?: ?/ ?[+-](?:N|X))?\s*(?:ATK|DEF|\[Health\]|Health|/)?|\b(?:ATK|DEF)\b}i],
      [:grant_keyword, grant],
      [:prevent, /\bprevent/i],
      [:interrupt, /\binterrupt/i],
      [:control, /\b(?:take|gain|taking) control\b|under your control/i],
      [:attach, /\battach/i],
      [:remove_game, /from the game/i],
      [:flip, /\bflip\b/i],
      [:random, /roll a die|flip a coin|\brandom/i],
      [:cost_mod, /\b(?:pay|costs?) \(?(?:N|X)\)? (?:less|more)|(?:less|more) to play|additional cost/i],
      [:extra_turn, /extra turn/i],
      [:resource, /resource/i],
      [:counter, /\bcounters?\b/i],
      [:choose, /\bchoose\b|\bname\b/i],
      [:win_lose, /win the game|lose the game/i],
      [:replacement_instead, /\binstead\b/i],
      [:graveyard, /graveyard/i],
      [:combat_ctrl, /remove .{0,25}from combat|attack(?:s|ed|ing)? (?:again|this turn)|cannot attack|can.t attack|can.t be attacked|\bdefend/i],
      [:transform, /\bbecomes?\b|\btransform/i],
      [:copy, /\bcopy\b|\bcopies of\b/i]
    ]
    Vocabulary.new(keywords: keywords, patterns: patterns)
  end

  # Decide what sort of power a paragraph is. Order matters: the first match wins.
  def kind(paragraph, name, vocab)
    text = strip_reminders(paragraph)
    own = text.gsub(SELF_REFERENCE, 'THIS')
    first = self_name(name)
    own = own.gsub(first, 'THIS') unless first.empty?
    return :deck_restriction if text.match?(DECK_RESTRICTION) && text.size < 120 && !text.match?(/>>>|[Ww]hen|deals?|draw/)
    return :quest_cost if text.match?(QUEST_COST) && text.size < 140
    stripped = text.strip
    if stripped.match?(KEYWORD_LIST) && stripped.split(', ').all? { |k| vocab.keywords.include?(k.sub(/ (?:\d+|X)\z/, '')) }
      return :keyword
    end
    return :quest_reward if text.match?(/\AReward:/)
    return :activated if text.include?('>>>')
    return :replacement if text.match?(/\bwould\b/) && text.match?(/\binstead\b|\bprevent\b|\bskip\b/)
    return :static if text.match?(/\A(?:Ongoing:|While\b|As long as\b)/)
    return :triggered if text.match?(/\A(?:When|Whenever|At the (?:start|end)|After|Before|At end|At start|Each time|On your turn, (?:when|at))\b/)
    return :triggered if text.match?(/\A[A-Z][\w ]{0,25}: (?:When|Whenever|At the)/)
    return :enter_replacement if text.match?(/\A(?:As |If .* (?:enters|would))/)
    if text.match?(/\b(?:have|has|get|gets|can't|cannot|can) /) &&
       own.match?(/\A(?:THIS|Allies|Other|Opposing|Your|Each|Equipment|Heroes|Weapons|Non-|Attached|The)/)
      return :static
    end
    :oneshot_or_other
  end

  def event_names(kind, text)
    return [] unless %i[triggered activated replacement enter_replacement].include?(kind)
    head = kind == :activated ? text.split('>>>').first.to_s : text.split(/,|>>>|:/, 2).first.to_s
    subject = kind == :replacement ? text : head
    EVENTS.select { |_, pattern| subject.match?(pattern) }.map(&:first)
  end

  def classify_paragraph(paragraph, name, vocab)
    ability = kind(paragraph, name, vocab)
    text = strip_reminders(paragraph)
    normalized = normalize(paragraph, name)
    primitives = if SKIPPED.include?(ability)
                   []
                 else
                   vocab.patterns.select { |_, pattern| normalized.match?(pattern) }.map(&:first)
                 end
    Paragraph.new(text: paragraph, kind: ability, normalized: normalized, primitives: primitives,
                  events: event_names(ability, text), scales: text.match?(SCALING), condition: text.match?(CONDITION))
  end

  # 0 vanilla or keyword-only, 1 simple composition, 2 composed with conditions,
  # scaling or several paragraphs, 3 needs bespoke engine support (replacement
  # effects, control change, transforms, choices, counters, unrecognised text).
  def tier(paragraphs)
    rules = paragraphs.reject { |p| SKIPPED.include?(p.kind) }
    return 0 if rules.empty?
    return 3 if rules.any? { |p| p.primitives.empty? }
    return 3 if rules.any? { |p| %i[replacement enter_replacement].include?(p.kind) || !(p.primitives & HEAVY).empty? }
    return 2 if rules.size > 2 || rules.any? { |p| p.primitives.size > 2 || p.scales || p.condition }
    1
  end

  def classify(entries)
    vocab = vocabulary(keywords(entries))
    entries.map do |entry|
      paragraphs = split_paragraphs(entry.body).map { |text| classify_paragraph(text, entry.name, vocab) }
      Card.new(entry: entry, paragraphs: paragraphs, tier: tier(paragraphs))
    end
  end

  def rule_paragraphs(card) = card.paragraphs.reject { |p| SKIPPED.include?(p.kind) }

  def summary(cards)
    rules = cards.flat_map { |card| rule_paragraphs(card) }
    {
      cards: cards.size,
      rule_paragraphs: rules.size,
      kinds: rules.map(&:kind).tally,
      primitives: rules.flat_map(&:primitives).tally.sort_by { |_, n| -n }.to_h,
      events: rules.flat_map(&:events).tally.sort_by { |_, n| -n }.to_h,
      tiers: cards.map(&:tier).tally.sort.to_h,
      paragraphs_without_primitive: rules.count { |p| p.primitives.empty? }
    }
  end

  # The building blocks a card needs: its ability kinds, primitives and trigger events.
  def atoms(card)
    rule_paragraphs(card).flat_map do |p|
      [:"kind:#{p.kind}", *p.primitives, *p.events.map { |e| :"event:#{e}" }]
    end.uniq
  end

  # Greedy order in which to build blocks so the most cards (tiers 0 to 2)
  # become fully expressible soonest. Returns [[atom, cards_covered_so_far], ...].
  def coverage_order(cards)
    pool = cards.select { |card| card.tier < 3 }.map { |card| atoms(card) }
    remaining = pool.flatten.uniq
    chosen = []
    order = []
    covered = ->(set) { pool.count { |needed| (needed - set).empty? } }
    until remaining.empty?
      best = remaining.max_by { |atom| [covered.call(chosen + [atom]), pool.count { |needed| needed.include?(atom) }] }
      chosen << best
      remaining.delete(best)
      order << [best, covered.call(chosen)]
    end
    order
  end

  def csv_row(fields)
    fields.map do |field|
      text = field.to_s
      text.match?(/[",\n\r]/) ? "\"#{text.gsub('"', '""')}\"" : text
    end.join(',')
  end

  def csv(cards)
    rows = cards.map do |card|
      rules = rule_paragraphs(card)
      csv_row([card.entry.header.split(' (').first, card.entry.type_line.split('—').first, card.tier,
               rules.map(&:kind).uniq.sort.join(';'), rules.flat_map(&:events).uniq.sort.join(';'),
               rules.flat_map(&:primitives).uniq.sort.join(';'), card.paragraphs.map(&:text).join(' <p> ')])
    end
    ([csv_row(%w[name type tier ability_kinds trigger_events primitives rules_text])] + rows).join("\n") + "\n"
  end
end

if $PROGRAM_NAME == __FILE__
  command = ARGV.shift
  abort 'Usage: ruby rules_survey.rb summary|coverage|csv [path/to/cards.txt]' unless %w[summary coverage csv].include?(command)
  path = ARGV.shift || File.join(__dir__, 'reference', 'cards.txt')
  begin
    cards = RulesSurvey.classify(CardReference.parse(File.read(path, encoding: 'UTF-8')))
    case command
    when 'summary' then puts JSON.pretty_generate(RulesSurvey.summary(cards))
    when 'coverage'
      puts JSON.pretty_generate(RulesSurvey.coverage_order(cards).each_with_index.map { |(atom, n), i| {'step'=>i+1, 'build'=>atom, 'cards_expressible'=>n} })
    when 'csv' then puts RulesSurvey.csv(cards)
    end
  rescue SystemCallError => e
    abort "Rules survey failed: #{e.message}"
  end
end
