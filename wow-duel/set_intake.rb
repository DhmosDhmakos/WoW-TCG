require 'json'
require 'yaml'
require 'pathname'

# Produce review material from Cardcarp's raw checkout. No runtime dependency.
module SetIntake
  module_function

  def record(path)
    value = YAML.safe_load(File.read(path, encoding: 'UTF-8'), permitted_classes: [], aliases: false)
    raise ArgumentError, "Expected a mapping in #{path}" unless value.is_a?(Hash)
    value
  end

  def normalized(name)
    name.unicode_normalize(:nfkc).tr("‘’", "''").strip.downcase
  end

  def candidate(blueprint, printing)
    # Ally class is a trait. In the simulator, "classes" restricts deck construction.
    supported = %w[name origin layout category trait cost damage health combat faction race class instant rule regulation errata]
    return if blueprint.any? { |key,value| !supported.include?(key) && ![nil,false,[],{}].include?(value) }
    return unless blueprint['layout'] == 'Standard' && blueprint['category'] == ['Ally']
    return unless Array(blueprint['rule']).empty? && Array(blueprint['trait']).empty?
    return unless Array(blueprint['errata']).empty? && !blueprint['instant']
    stats = %w[cost damage health].map { |key| blueprint[key].to_s }
    return unless stats.all? { |stat| stat.match?(/\A\d+\z/) }
    return unless %w[Alliance Horde Neutral].include?(blueprint['faction'])
    return unless blueprint['combat'].is_a?(String) && !blueprint['combat'].empty?
    cost, attack, health = stats.map(&:to_i)
    data = {'type'=>'ally', 'cost'=>cost, 'attack'=>attack, 'health'=>health,
            'school'=>blueprint['combat'], 'keywords'=>[],
            'traits'=>[blueprint['race'], *Array(blueprint['class'])].compact.join(' '),
            'printing'=>"#{printing.fetch('set')}-#{printing.fetch('index')}",
            'rarity'=>printing['rarity']}
    data['faction']=blueprint['faction'] unless blueprint['faction']=='Neutral'
    data
  end

  def build(checkout, set_folder, catalog, heroes)
    root = Pathname(checkout).join('data')
    cards = root.join('card').realpath
    folder = cards.join(set_folder).realpath
    raise ArgumentError, 'Choose a set inside data/card' unless folder.to_s.start_with?(cards.to_s + File::SEPARATOR)
    paths = folder.children.select { |p| p.file? && p.extname=='.yml' }.sort
    raise ArgumentError, "No printing files in #{folder}" if paths.empty?
    by_id = paths.group_by { |p| record(p).fetch('blueprint') }
    # At its origin the blueprint has a companion printing at the same relative
    # path. That printing supplies the canonical ID, including punctuation rules.
    definitions = {}
    source_root = root.join('blueprint')
    origins = by_id.keys.group_by { |id| id.split('-').last }
    Dir.glob(source_root.join('**','*.yml').to_s).sort.each do |file|
      bp = record(file)
      origin = bp.fetch('origin')
      next unless origins.fetch(origin.split('-').last, []).any? { |id| id.end_with?("-#{origin}") }
      relative = Pathname(file).relative_path_from(source_root)
      id = record(cards.join(relative)).fetch('blueprint')
      next unless by_id.key?(id)
      raise ArgumentError, "Duplicate blueprint #{id}" if definitions.key?(id)
      definitions[id] = bp
    end
    existing = (catalog.keys + heroes).group_by { |n| normalized(n) }
    names = definitions.keys.group_by { |id| normalized(definitions.fetch(id).fetch('name')) }
    by_id.map do |id, files|
      bp = definitions.fetch(id) { raise ArgumentError, "Missing blueprint #{id}" }
      hits = existing.fetch(normalized(bp.fetch('name')), [])
      prints = files.map { |f| record(f).merge('source'=>f.relative_path_from(cards).to_s) }
      draft = candidate(bp, prints.first)
      status = if names.fetch(normalized(bp['name'])).size>1
                 'name collision'
               elsif !hits.empty?
                 'compare existing implementation'
               elsif draft
                 'review ally candidate'
               else
                 'implement mechanics'
               end
      row = {'blueprint_id'=>id, 'status'=>status, 'simulator_matches'=>hits,
             'printings'=>prints, 'blueprint'=>bp}
      row['candidate']=draft if status=='review ally candidate'
      row
    end
  end
end

if $PROGRAM_NAME == __FILE__
  abort 'Usage: ruby set_intake.rb CARDCARP_CHECKOUT SET_FOLDER_UNDER_DATA_CARD' unless ARGV.size==2
  require_relative 'duel'
  begin
    checkout, folder = ARGV
    rows=SetIntake.build(checkout,folder,Duel::CARDS,Duel::HEROES)
    puts JSON.pretty_generate(rows)
    warn rows.group_by { |r| r['status'] }.map { |s,group| "#{group.size} #{s}" }.join(', ')
  rescue ArgumentError, KeyError, SystemCallError, Psych::Exception => e
    abort "Set intake failed: #{e.message}"
  end
end
