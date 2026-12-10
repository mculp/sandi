# frozen_string_literal: true

require "minitest/mock"
require_relative "autocorrect_helper"
require_relative "test_helper"

# Opt-in rules from Sandi Metz's books that Prism can count exactly, without RuboCop or an API key.
module RulesFixtures
  ALL_RULES = "HideInstanceVariables, ArgumentOrder, ExplicitDefaults, AvoidSuper, ShallowHierarchy, NoPrivateTestCalls"

  GEAR = <<~RUBY
    class Gear
      def initialize(chainring, cog)
        @chainring = chainring
        @cog = cog
      end

      def ratio
        @chainring / @cog.to_f
      end
    end
  RUBY

  CLEAN_GEAR = <<~RUBY
    class Gear
      attr_reader :chainring, :cog

      def initialize(chainring:, cog:)
        @chainring = chainring
        @cog = cog
      end

      def ratio
        chainring / cog.to_f
      end
    end
  RUBY

  ACCESSORS = <<~RUBY
    class Box
      def initialize(items)
        @items = items
        @total = @items.size
      end

      def items = @items
      def cached = @cached ||= compute
      def ready? = @ready
      def self.all = @all ||= []
      def items=(value) = (@items = value)
      define_method(:count) { @count }
    end
  RUBY

  COMPOUND_READS = <<~RUBY
    class Counter
      def bump
        @count += 1
        @label ||= "none"
        @flag &&= true
      end
    end
  RUBY

  NESTED_IVAR = <<~RUBY
    class Outer
      def value
        Class.new { def inner = @value }
      end

      def assign = (@other = @hidden)
      define_method(:other) { @value }
    end
  RUBY

  ROAD_BIKE = <<~RUBY
    class RoadBike < Bicycle
      def initialize(tape_color:)
        super()
        @tape_color = tape_color
      end

      def spares
        super.merge(tape_color: tape_color)
      end
    end
  RUBY
end

module RulesHelpers
  include RulesFixtures

  def sandi_rules(*names) = write(".sandi.yml", body: "rules:\n#{names.map { |name| "  - #{name}\n" }.join}")

  def setup_rule(rule:, source:, path: "lib/a.rb") = setup_rule_files(rule: rule, files: {path => source})

  def setup_rule_and_guideline
    write(".sandi.yml", body: "rules:\n  - HideInstanceVariables\nguidelines:\n  - Demeter\n")
    jev { 0.1 }
    write("lib/gear.rb", body: CLEAN_GEAR)
    rubocop_clean(["lib/gear.rb"])
  end
end

class HideInstanceVariablesRuleTest < SandiCase
  include RulesHelpers

  def test_rules_are_off_unless_the_project_names_them
    write("lib/gear.rb", body: GEAR)
    setup_baseline("lib/gear.rb" => [])
    refute_includes out, "rules:"
    refute_includes baseline, '"rules"'
  end

  def test_an_unknown_rule_is_misuse_and_the_ones_sandi_has_are_named
    sandi_rules("NotARule")
    setup_rubocop("lib/a.rb" => [])
    assert_equal 2, sandi(key: nil)
    assert_includes err, "NotARule"
    assert_includes err, ALL_RULES
  end

  def test_instance_variable_reads_outside_initialize_and_their_accessor_count
    setup_rule(rule: "HideInstanceVariables", source: GEAR, path: "lib/gear.rb")
    assert_equal 1, sandi(key: nil)
    assert_includes out, "rules: 2 (HideInstanceVariables 2) in 1 of 1 files"
    assert_includes out, "worse: lib/gear.rb HideInstanceVariables 0 -> 2"
    assert_includes out, "  lib/gear.rb:8 HideInstanceVariables"
  end

  def test_initialize_accessors_predicates_writers_and_define_method_accessors_are_allowed
    setup_rule(rule: "HideInstanceVariables", source: ACCESSORS)
    assert_equal 0, sandi(key: nil)
    assert_includes out, "rules: 0 () in 0 of 1 files"
  end

  def test_compound_assignments_outside_an_accessor_count_as_reads
    setup_rule(rule: "HideInstanceVariables", source: COMPOUND_READS)
    assert_equal 1, sandi(key: nil)
    assert_includes out, "rules: 3 (HideInstanceVariables 3) in 1 of 1 files"
  end

  def test_nested_classes_right_hand_reads_and_other_define_methods_count
    setup_rule(rule: "HideInstanceVariables", source: NESTED_IVAR)
    assert_equal 1, sandi(key: nil)
    assert_includes out, "rules: 3 (HideInstanceVariables 3) in 1 of 1 files"
  end
end

class ArgumentOrderAndAvoidSuperRuleTest < SandiCase
  include RulesHelpers

  def test_methods_with_more_than_one_positional_parameter_count
    source = "def a(x, y) = x\ndef b(x, y = 1) = x\ndef c(x, *r, z) = x\ndefine_method(:d) { |x, y| x }\n"
    setup_rule(rule: "ArgumentOrder", source: source)
    assert_equal 1, sandi(key: nil)
    assert_includes out, "rules: 4 (ArgumentOrder 4) in 1 of 1 files"
  end

  def test_single_positional_keyword_splat_block_numbered_and_index_writer_parameters_are_allowed
    source = "def a = 1\ndef b(x) = x\ndef c(x, y:, z: 1) = x\ndef d(*a, &b) = a\n" \
             "def []=(k, v) = v\ndefine_method(:e) { |x:| x }\ndefine_method(:f) { _1 + 1 }\n"
    setup_rule(rule: "ArgumentOrder", source: source)
    assert_equal 0, sandi(key: nil)
    assert_includes out, "rules: 0 () in 0 of 1 files"
  end

  def test_super_and_forwarding_super_both_count_for_avoid_super
    setup_rule(rule: "AvoidSuper", source: ROAD_BIKE, path: "lib/road_bike.rb")
    assert_equal 1, sandi(key: nil)
    assert_includes out, "rules: 2 (AvoidSuper 2) in 1 of 1 files"
    assert_includes out, "  lib/road_bike.rb:3 AvoidSuper"
    assert_includes out, "  lib/road_bike.rb:8 AvoidSuper"
  end

  def test_a_subclass_using_hooks_without_super_has_zero_avoid_super_counts
    source = "class RoadBike < Bicycle\n  def post_initialize(tape_color:) = (@tape_color = tape_color)\nend\n"
    setup_rule(rule: "AvoidSuper", source: source)
    assert_equal 0, sandi(key: nil)
  end

  def test_the_baseline_records_enabled_rules_and_counts_shrink_when_fixed
    setup_rule(rule: "HideInstanceVariables", source: GEAR, path: "lib/gear.rb")
    assert_equal 0, sandi("--update", "--allow-increase", key: nil)
    write("lib/gear.rb", body: CLEAN_GEAR)
    assert_equal 0, sandi(key: nil)
    assert_includes out, "improved: lib/gear.rb HideInstanceVariables 2 -> 0"
  end

  def test_recorded_rule_offenses_pass_without_printing_pointers
    setup_rule(rule: "HideInstanceVariables", source: GEAR, path: "lib/gear.rb")
    assert_equal 0, sandi("--update", "--allow-increase", key: nil)
    assert_equal 0, sandi(key: nil)
    assert_includes out, "rules: 2 (HideInstanceVariables 2) in 1 of 1 files"
    refute_includes out, "lib/gear.rb:8"
  end

  def test_multiple_rules_count_together_and_report_each_by_name
    sandi_rules("HideInstanceVariables", "ArgumentOrder", "AvoidSuper")
    write("lib/gear.rb", body: GEAR)
    setup_rubocop("lib/gear.rb" => [])
    assert_equal 1, sandi(key: nil)
    assert_includes out, "rules: 3 (ArgumentOrder 1, HideInstanceVariables 2) in 1 of 1 files"
  end

  def test_rules_and_guidelines_share_a_single_parse_per_file
    setup_rule_and_guideline
    parses = 0
    real = Prism.method(:parse_file)
    Prism.stub(:parse_file, ->(path) { parses += 1; real.call(path) }) { sandi }
    assert_equal 1, parses
  end
end

class AutocorrectRulesTest < SandiCase
  include AutocorrectHelper
  include RulesFixtures

  def test_autocorrect_fixes_an_opt_in_rule_and_tells_the_model_about_it
    yml = "rules:\n  - HideInstanceVariables\n  - ArgumentOrder\n#{TESTED}"
    assert_equal 0, autocorrect(GEAR, sandi_yml: yml) { fenced(CLEAN_GEAR) }
    assert_equal CLEAN_GEAR, read("lib/a.rb")
    assert_rule_problems_sent
  end

  def test_autocorrect_rejects_a_rewrite_that_introduces_an_opt_in_rule_offense
    yml = "rules:\n  - AvoidSuper\n#{TESTED}"
    assert_equal 0, autocorrect(SLOW, sandi_yml: yml) { first_then(first: "def total = super\n", rest: QUICK) }
    assert_includes asked.last, "AvoidSuper rose from 0 to 1"
    assert_equal QUICK, read("lib/a.rb")
  end

  private

  def assert_rule_problems_sent
    assert_includes told, "- HideInstanceVariables:"
    assert_includes asked.first, "line 2: ArgumentOrder:"
    assert_includes asked.first, "line 8: HideInstanceVariables:"
  end
end
