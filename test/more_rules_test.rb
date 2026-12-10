# frozen_string_literal: true

require_relative "autocorrect_helper"
require_relative "test_helper"

# Fixtures and helpers for ExplicitDefaults, ShallowHierarchy, and NoPrivateTestCalls.
module MoreRulesFixtures
  OR_DEFAULTS = <<~RUBY
    class Gear
      def initialize(args)
        @chainring = args[:chainring] || 40
        @cog = args["cog"] || 11
      end
    end
  RUBY

  FETCH_DEFAULTS = <<~RUBY
    class Gear
      def initialize(args)
        @chainring = args.fetch(:chainring, 40)
        @cog = args.fetch("cog", 11)
        @first = items[0] || 1
        args[:cached] ||= 5
      end
    end
  RUBY

  SHALLOW = <<~RUBY
    module Shop
      class Bike; end
      class RoadBike < Bike; end
      class CustomError < StandardError; end
    end
  RUBY

  DEEP = <<~RUBY
    module Shop
      class RecumbentRoadBike < RoadBike; end
    end
  RUBY

  PRIVATE_TEST = <<~RUBY
    class GearTest < Minitest::Test
      def test_internals
        gear.send(:cog)
        gear.__send__("ratio")
        gear.instance_variable_get(:@cog)
        gear.instance_variable_set(:@cog, 12)
      end
    end
  RUBY

  PUBLIC_TEST = <<~RUBY
    class GearTest < Minitest::Test
      def test_public
        gear.public_send(:ratio)
        socket.send(payload, 0)
        assert_equal 2, gear.ratio
      end
    end
  RUBY
end

module MoreRulesHelpers
  include MoreRulesFixtures
end

class ExplicitDefaultsRuleTest < SandiCase
  include MoreRulesHelpers

  def test_or_defaults_on_hash_keys_count_for_explicit_defaults
    setup_rule_files(rule: "ExplicitDefaults", files: {"lib/gear.rb" => OR_DEFAULTS})
    assert_equal 1, sandi(key: nil)
    assert_includes out, "rules: 2 (ExplicitDefaults 2) in 1 of 1 files"
    assert_includes out, "  lib/gear.rb:3 ExplicitDefaults"
    assert_includes out, "  lib/gear.rb:4 ExplicitDefaults"
  end

  def test_fetch_integer_indexing_and_or_write_memoization_are_allowed
    setup_rule_files(rule: "ExplicitDefaults", files: {"lib/gear.rb" => FETCH_DEFAULTS})
    assert_equal 0, sandi(key: nil)
    assert_includes out, "rules: 0 () in 0 of 1 files"
  end
end

class ShallowHierarchyRuleTest < SandiCase
  include MoreRulesHelpers

  def test_one_level_of_project_inheritance_and_external_superclasses_are_allowed
    setup_rule_files(rule: "ShallowHierarchy", files: {"lib/bikes.rb" => SHALLOW})
    assert_equal 0, sandi(key: nil)
    assert_includes out, "rules: 0 () in 0 of 1 files"
  end

  def test_two_or_more_levels_of_project_inheritance_count_across_files
    setup_rule_files(rule: "ShallowHierarchy", files: {"lib/bikes.rb" => SHALLOW, "lib/recumbent.rb" => DEEP})
    assert_equal 1, sandi(key: nil)
    assert_includes out, "rules: 1 (ShallowHierarchy 1) in 1 of 2 files"
    assert_includes out, "  lib/recumbent.rb:2 ShallowHierarchy"
  end

  def test_cyclic_inheritance_does_not_loop_forever
    setup_rule_files(rule: "ShallowHierarchy", files: {"lib/cycle.rb" => "class A < B; end\nclass B < A; end\n"})
    assert_equal 0, sandi(key: nil)
  end
end

class NoPrivateTestCallsRuleTest < SandiCase
  include MoreRulesHelpers

  def test_send_and_instance_variable_reflection_in_test_files_count
    setup_rule_files(rule: "NoPrivateTestCalls", files: {"test/gear_test.rb" => PRIVATE_TEST})
    assert_equal 1, sandi(key: nil)
    assert_includes out, "rules: 4 (NoPrivateTestCalls 4) in 1 of 1 files"
    assert_includes out, "  test/gear_test.rb:3 NoPrivateTestCalls"
  end

  def test_public_send_non_literal_send_and_non_test_files_are_allowed
    setup_rule_files(rule: "NoPrivateTestCalls", files: {"test/gear_test.rb" => PUBLIC_TEST, "lib/gear.rb" => "def call(x) = x.send(:go)\n"})
    assert_equal 0, sandi(key: nil)
    assert_includes out, "rules: 0 () in 0 of 2 files"
  end
end

class AutocorrectMoreRulesTest < SandiCase
  include AutocorrectHelper
  include MoreRulesFixtures

  def test_autocorrect_reports_explicit_defaults_problems_and_guidance
    yml = "rules:\n  - ExplicitDefaults\n#{TESTED}"
    assert_equal 0, autocorrect(OR_DEFAULTS, sandi_yml: yml) { fenced(FETCH_DEFAULTS) }
    assert_includes told, "- ExplicitDefaults:"
    assert_includes asked.first, "line 3: ExplicitDefaults:"
  end
end
