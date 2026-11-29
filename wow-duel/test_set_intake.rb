require 'minitest/autorun'
require 'tmpdir'
require 'fileutils'
require_relative 'set_intake'

class SetIntakeTest < Minitest::Test
  def write(root,kind,set,file,data)
    dir=File.join(root,'data',kind,set)
    FileUtils.mkdir_p(dir)
    File.write(File.join(dir,file), data.to_yaml)
  end

  def test_printings_share_work_and_distinct_cards_keep_their_own_review
    Dir.mktmpdir do |root|
      origin='alpha-001'
      bp={'origin'=>origin,'name'=>'First Ally','layout'=>'Standard','category'=>['Ally'],
          'cost'=>'2','damage'=>2,'health'=>2,'combat'=>'Melee','faction'=>'Horde',
          'race'=>'Orc','class'=>['Warrior'],'rule'=>[]}
      id="first-ally-#{origin}"
      printing={'blueprint'=>id,'index'=>'001','set'=>'Alpha','rarity'=>'Common'}
      write(root,'blueprint','alpha','001-ally.yml',bp)
      write(root,'card','alpha','001-ally.yml',printing)
      %w[014 015].each { |n| write(root,'card','beta',"#{n}-reprint.yml",printing.merge('index'=>n,'set'=>'Beta')) }
      rows=SetIntake.build(root,'beta',{},[])
      assert_equal 1,rows.size
      row=rows.first
      assert_equal %w[014 015],row['printings'].map { |p| p['index'] }
      assert_equal 'review ally candidate',row['status']
      assert_equal 'Orc Warrior',row['candidate']['traits']
      refute row['candidate'].key?('classes')
      assert_equal 'compare existing implementation',SetIntake.build(root,'beta',{'First Ally'=>{}},[]).first['status']
      other=bp.merge('origin'=>'beta-016','rule'=>[{'type'=>'Ability','text'=>'Draw a card.'}])
      write(root,'blueprint','beta','016-other.yml',other)
      write(root,'card','beta','016-other.yml',printing.merge('blueprint'=>'first-ally-beta-016','index'=>'016','set'=>'Beta'))
      rows=SetIntake.build(root,'beta',{},[])
      assert rows.all? { |r| r['status']=='name collision' && !r.key?('candidate') }
      assert_nil SetIntake.candidate(other,printing)
      write(root,'card','beta','017-missing.yml',printing.merge('blueprint'=>'missing-beta-017'))
      assert_raises(ArgumentError) { SetIntake.build(root,'beta',{},[]) }
    end
  end
end
