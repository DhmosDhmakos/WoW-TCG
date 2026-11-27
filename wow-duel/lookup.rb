# Print matching lines with their PDF page number and surrounding text.
kind = ARGV.shift
phrase = ARGV.join(' ').strip
abort 'Usage: ruby lookup.rb cards|rules "search phrase"' unless %w[cards rules].include?(kind) && !phrase.empty?
pages = File.read(File.join(__dir__, 'reference', "#{kind}.txt")).split("\f")
found = false
pages.each_with_index do |page,i|
  lines = page.lines
  lines.each_index do |j|
    next unless lines[j].downcase.include?(phrase.downcase)
    puts "\nPage #{i+1}\n#{lines[[0,j-1].max..j+6].join}"
    found = true
  end
end
abort 'No matching line. Try a shorter phrase.' unless found
