require_relative 'duel'

module Bot
  def self.choose(view, seat)
    own = view[:players][seat]
    enemy = view[:players][1-seat][:field]
    moves = view[:moves]
    moves.max_by do |move|
      op, x, y = move.split('|')
      case op
      when 'target entry','apply','decline_effect'
        id = op == 'target entry' ? x : view[:entry_target]
        opp = view[:players][1-seat]
        target = (opp[:field]+opp[:weapons]+opp[:armor]).find { |c| c[:id] == id }
        op == 'decline_effect' ? 0 : (target ? 20 + target.fetch(:atk,0) : -5)
      when 'choose effect'
        next 20 if x.start_with?('Pay ') || x=='Reveal and take'
        next -1 if ['Decline','Search without finding'].include?(x)
        ally=own[:field].find { |c| c[:id]==x }
        ally ? -ally[:atk] : 1
      when 'quest choice','recover pet'
        Duel::CARDS.fetch(x,{}).fetch('cost',0)
      when 'first', 'keep' then 10
      when 'mulligan' then view[:hand].none? { |n| Duel::CARDS[n]['cost'] < 3 } ? 20 : 0
      when 'strike', 'use armor' then 20
      when 'destroy'
        weapon = (own[:weapons] + own[:armor] + Array(own[:items]) + view[:attachments] + own[:field]).find { |w| w[:id] == x }
        -Duel::CARDS[weapon[:name]].fetch('attack', 0) + (weapon[:ready] ? 0 : 0.5)
      when 'place quest' then 125
      when 'complete' then view[:hand].size < 3 ? 32 : 5
      when 'Abbie trigger'
        up = own[:field].find { |c| c[:id] == x }
        down = enemy.find { |c| c[:id] == y }
        (up ? 20 + (up[:ready] && up[:born] < view[:turn] ? 5 : 0) : 0) +
          (down ? 20 + [down[:atk], 5].min : 0)
      when 'Warrax flip' then view[:phase] == :attack && view[:active] != seat ? 29 : -2
      when 'Ta’zo flip'
        target = enemy.find { |c| c[:id] == x }
        target && target[:hp] - target[:damage] <= 3 ? 45 : -2
      when 'Blaine flip'
        view[:players][1-seat][:armor].any? { |e| e[:id] == x } ? 38 : -10
      when 'battle cry' then own[:field].size >= 3 ? 34 : -1
      when 'strength' then own[:field].first[:ready] ? 24 : -1
      when 'throw weapon'
        target = enemy.find { |c| c[:id] == y }
        target && target[:hp]-target[:damage] <= 4 ? 38 : -2
      when 'resource'
        # Build a curve and keep at least one affordable ally when possible.
        cost = Duel::CARDS[x]['cost']
        own[:resources] < 7 ? 100 + cost + view[:hand].count(x) - (Duel::CARDS[x]['enters'] ? 6 : 0) : -1
      when 'effect discard','quest discard','discard' then Duel::CARDS[x]['cost'] + view[:hand].count(x)
      when 'play'
        card = Duel::CARDS[x]
        if card['type']=='item'
          24
        elsif card['type'] == 'armor'
          own[:armor].empty? ? 31 : -1
        elsif card['effect'] == 'destroy equipment'
          opposing = view[:players][1-seat]
          (opposing[:weapons] + opposing[:armor]).any? { |e| e[:id] == y } ? 39 : -1
        elsif card['effect'] == 'interrupt'
          view[:links].any? { |l| l[:id] == y && l[:owner] != seat } ? 42 : -3
        elsif %w[recover resurrect].include?(card['effect'])
          20 + Duel::CARDS.fetch(y.sub(/ #\d+\z/,''))['cost']
        elsif ['chain lightning','multi-shot','cleave'].include?(card['effect'])
          y.split(':').each_with_index.sum do |id,i|
            damage = {'cleave'=>1,'multi-shot'=>2}.fetch(card['effect'],3-i)
            enemy.any? { |c| c[:id]==id } ? 10*damage : -10*damage
          end
        elsif ['mind damage','hit','hit and draw','drain','shock'].include?(card['effect'])
          enemy.any? { |c| c[:id]==y } ? 22 + card['amount'] : -3
        elsif card['effect']=='aimed shot'
          key,amount = y.split(':')
          enemy.any? { |c| c[:id]==key } ? 8+amount.to_i*3 : -5
        elsif card['effect']=='look four'
          19
        elsif card['tick'] || card['effect'] == 'freeze'
          target = enemy.find { |c| c[:id] == y }
          target ? 28 : -3
        elsif card['effect'] == 'area damage'
          22 + enemy.count { |c| c[:hp] - c[:damage] <= 3 } * 8
        elsif card['effect']
          target = enemy.find { |c| c[:id] == y }
          next -4 unless target
          case card['effect']
          when 'destroy ally', 'return ally' then 26 + target[:atk]
          when 'exhaust ally' then target[:ready] && target[:keys].include?('Protector') ? 17 : -2
          else view[:combat]&.include?(y) && target[:atk].positive? ? 18 : -2
          end
        elsif card['type'] == 'weapon'
          own[:weapons].empty? ? 34 : -1
        elsif card['type'] == 'ally'
          25 + card['cost']
        else
          target = enemy.find { |c| c[:id] == y }
          next -10 unless target
          lethal = target[:hp] - target[:damage] <= card['damage']
          if target == enemy.first
            lethal ? 200 : 8
          else
            lethal ? 40 + target[:atk] : -2
          end
        end
      when 'smash'
        target=enemy.find { |c| c[:id]==y }
        target ? 32+target[:atk] : -1
      when 'purify grave'
        own[:field].any? { |c| c[:id]==x && c[:damage].positive? } ? 8 : -1
      when 'gamble'
        6-Duel::CARDS[y]['cost']
      when 'invoke'
        source = own[:field].find { |c| c[:id]==x }
        first,second = y.to_s.split(':')
        case source&.dig(:name)
        when 'Chromie' then 27
        when 'Leeroy Jenkins' then source[:ready] && source[:born]==view[:turn] && !source[:keys].include?('Ferocity') ? 21 : -1
        when 'Seva Shadowdancer'
          patient = own[:field].find { |c| c[:id]==first }
          patient && second.to_i.positive? && second.to_i<=patient[:damage] ? 12+second.to_i : -1
        when 'Lorekeeper Darian' then first=="P#{2-seat}" && second.to_i.positive? ? second.to_i : -1
        when 'Saltwater Snapjaw' then view[:combat]&.include?(x) && !source[:prevent_damage] ? 12 : -1
        when 'Mezzik Darkspark'
          victim = own[:field].find { |c| c[:id]==first }
          target = enemy.find { |c| c[:id]==second }
          target && victim && victim[:atk]>=target[:hp]-target[:damage] ? 30 : -1
        else -1
        end
      when 'attack'
        attacker = own[:field].find { |c| c[:id] == x }
        target = enemy.find { |c| c[:id] == y }
        armed = attacker == own[:field].first && own[:weapons].any? do |w|
          w[:ready] && own[:available] >= Duel::CARDS[w[:name]]['strike']
        end
        next -1 if attacker[:atk].zero? && !armed
        if target == enemy.first
          15 + attacker[:atk] * 0.1
        elsif attacker[:atk] >= target[:hp] - target[:damage] &&
              (attacker[:keys].include?('Long-Range') || target[:atk] < attacker[:hp] - attacker[:damage])
          20 + target[:atk]
        else
          -1
        end
      when 'protect'
        attacker = enemy.find { |c| c[:id] == view[:combat].first }
        defender = own[:field].find { |c| c[:id] == view[:combat].last }
        blocker = own[:field].find { |c| c[:id] == x }
        if attacker[:atk] < blocker[:hp] - blocker[:damage] || defender[:hp] - defender[:damage] <= attacker[:atk]
          15 + blocker[:atk]
        else
          -1
        end
      else 0
      end
    end
  end
end
