require 'fileutils'
require 'tempfile'
require 'securerandom'

class DeckCollection
  def initialize(starters,folder)
    @starters=starters
    @folder=folder
  end

  def path(id)
    return File.join(__dir__,"#{id}.json") if @starters.include?(id)
    raise ArgumentError,'Unknown deck' unless id.is_a?(String) && id.match?(/\Acustom-[a-f0-9]{32}\z/)
    file=File.join(@folder,"#{id}.json")
    raise ArgumentError,'Unknown deck' unless File.file?(file)
    file
  end

  def saved(seat)
    Dir.glob(File.join(@folder,'custom-*.json')).sort.map do |file|
      deck=JSON.parse(File.read(file))
      deck.delete('cards') unless deck['owner']==seat
      deck.merge('id'=>File.basename(file,'.json'))
    end
  end

  def delete(seat,id,version)
    raise ArgumentError,'Starter decks are read-only' if @starters.include?(id)
    path(id)
    File.open(File.join(@folder,'.collection.lock'),File::RDWR|File::CREAT,0600) do |lock|
      lock.flock(File::LOCK_EX)
      file=path(id)
      deck=JSON.parse(File.read(file))
      raise ArgumentError,'This deck belongs to the other seat' unless deck['owner']==seat
      raise ArgumentError,'Deck changed. Reload it before deleting.' unless deck['version']==version
      File.delete(file)
    end
  end

  def save(seat,input)
    name=input['name']
    raise ArgumentError,'Give the deck a name of up to 80 characters' unless name.is_a?(String) && (1..80).cover?(name.strip.size)
    errors=Duel.deck_errors(input['hero'],input['cards'])
    raise ArgumentError,errors.join('. ') unless errors.empty?
    FileUtils.mkdir_p(@folder)
    File.open(File.join(@folder,'.collection.lock'),File::RDWR|File::CREAT,0600) do |lock|
      lock.flock(File::LOCK_EX)
      write_deck(seat,input,name.strip)
    end
  rescue SystemCallError => e
    raise IOError,"Unable to save the deck (#{e.class.name.split('::').last})"
  end

  private def write_deck(seat,input,name)
    id=input['id']
    version=1
    if id
      raise ArgumentError,'Starter decks are read-only' if @starters.include?(id)
      old=JSON.parse(File.read(path(id)))
      raise ArgumentError,'This deck belongs to the other seat' unless old['owner']==seat
      raise ArgumentError,'Deck changed. Reload the saved deck or save a copy.' unless old['version']==input['version']
      version=old['version']+1
    else
      id="custom-#{SecureRandom.hex(16)}"
    end
    data={'name'=>name,'hero'=>input['hero'],'cards'=>input['cards'],'owner'=>seat,'version'=>version}
    Tempfile.create(['deck-','.tmp'],@folder) do |f|
      f.write(JSON.pretty_generate(data))
      f.close
      File.rename(f.path,File.join(@folder,"#{id}.json"))
    end
    data.merge('id'=>id)
  end

  def editor_data
    @editor_data ||= {
      heroes:Duel::HERO_DATA,
      restrictions:Duel::HEROES.to_h { |hero| [hero,Duel::CARDS.keys.reject { |n| Duel::CARDS[n]['token'] }.filter_map { |name|
        error=Duel.card_restriction(hero,name)
        [name,error] if error
      }.to_h] },
      starters:@starters.to_h { |id|
        hero,cards=Duel.load_deck(path(id))
        [id,{hero:hero,cards:cards.tally}]
      }
    }
  end
end
