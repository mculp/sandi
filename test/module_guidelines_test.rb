# frozen_string_literal: true

require "minitest/mock"
require_relative "autocorrect_helper"
require_relative "test_helper"

# Fixtures and helpers for the module place finder and eight additional Sandi Metz guidelines.
module ModuleGuidelinesFixtures
  ROLE = <<~RUBY
    module Shop
      LIMIT = 10

      class Bike
        def size = "M"
      end

      class RoadBike < Bike
        def tape = "red"
      end

      module Schedulable
        def schedulable?(starting:, ending:)
          !scheduled?(starting - lead_days, ending)
        end

        def lead_days = 0
      end
    end
  RUBY

  MIXIN_KINDS = <<~RUBY
    module Empty; end

    module Helpers
      include Enumerable
    end

    module Accessors
      attr_reader :name
    end

    module Dynamic
      define_method(:ping) { :pong }
    end

    module SingletonMethods
      class << self
        def build = new
      end
    end
  RUBY

  BIKE_TEST = <<~RUBY
    class BikeTest < Minitest::Test
      def test_size
        assert_equal "M", Shop::Bike.new.size
      end
    end
  RUBY
end

module ModuleGuidelinesHelpers
  include ModuleGuidelinesFixtures

  def asked_states
    @jev.requests.map { |request| request.body["state"] }.sort_by { |state| JSON.generate(state) }
  end

  def setup_guided(files, names, score: 0.1)
    guidelines(*names)
    jev { score }
    files.each { |path, source| write(path, source) }
    rubocop_reports(files.transform_values { [] })
  end

  def assert_noul_for(name, question, token)
    assert_equal "noul", question["type"], name
    assert_includes question["instructions"], token, name
    assert_equal %w[false true], question["criteria"].keys.sort, name
    refute question.key?("about"), name
  end

  def assert_all_noul(token)
    refute_empty @jev.requests
    @jev.requests.first.body["questions"].each { |name, q| assert_noul_for(name, q, token) }
  end
end

class ModulePlaceFinderTest < SandiCase
  include ModuleGuidelinesHelpers

  def test_module_guidelines_read_role_modules_and_skip_namespace_wrappers
    setup_guided({"lib/shop.rb" => ROLE}, %w[CohesiveRole ModuleCoupling])
    assert_equal 0, sandi
    expected = [{"module" => "module Schedulable\n  def schedulable?(starting:, ending:)\n" \
                             "    !scheduled?(starting - lead_days, ending)\n  end\n\n  def lead_days = 0\nend"}]
    assert_equal expected, asked_states
  end

  def test_modules_with_include_attr_reader_define_method_or_singleton_class_are_read
    setup_guided({"lib/mixins.rb" => MIXIN_KINDS}, %w[CohesiveRole])
    assert_equal 0, sandi
    assert_equal 4, asked_states.size
    refute(asked_states.any? { |state| state["module"].include?("Empty") })
  end

  def test_module_guidelines_ratchet_and_describe_modules_in_baseline
    setup_guided({"lib/shop.rb" => ROLE}, %w[CohesiveRole ModuleCoupling], score: 0.9)
    assert_equal 1, sandi
    assert_includes @out, "lib/shop.rb:12 CohesiveRole 0.9"
    assert_equal 0, sandi("--update", "--allow-increase")
    assert_includes JSON.parse(baseline).dig("guidelines", "counter"), "CohesiveRole, ModuleCoupling asked of modules"
  end

  def test_a_role_module_longer_than_the_limit_stops_at_a_class_worth_of_lines
    long = "module Huge\n#{"  def m = 1\n" * 120}end\n"
    setup_guided({"lib/huge.rb" => long}, %w[CohesiveRole])
    assert_equal 0, sandi
    assert_equal Sandi::Source::LINES, asked_states.first["module"].lines.size
  end

  def test_module_guidelines_ask_noul_questions_about_module
    setup_guided({"lib/shop.rb" => ROLE}, %w[CohesiveRole ModuleCoupling])
    assert_equal 0, sandi
    assert_all_noul("`module`")
  end
end

class AdditionalSandiGuidelinesTest < SandiCase
  include ModuleGuidelinesHelpers

  def test_feature_envy_and_command_query_mix_ask_about_methods
    setup_guided({"lib/shop.rb" => ROLE}, %w[FeatureEnvy CommandQueryMix])
    assert_equal 0, sandi
    assert_all_noul("`method`")
  end

  def test_explicit_interface_and_data_clump_ask_about_classes
    setup_guided({"lib/shop.rb" => ROLE}, %w[ExplicitInterface DataClump])
    assert_equal 0, sandi
    assert_all_noul("`class`")
  end

  def test_liskov_violation_asks_about_subclasses
    setup_guided({"lib/shop.rb" => ROLE}, %w[LiskovViolation])
    assert_equal 0, sandi
    assert_all_noul("`superclass`")
  end

  def test_mocks_subject_asks_about_tests
    setup_guided({"lib/shop.rb" => ROLE, "test/bike_test.rb" => BIKE_TEST}, %w[MocksSubject])
    assert_equal 0, sandi
    assert_all_noul("`test`")
  end
end

class AutocorrectModuleGuidelineTest < SandiCase
  include AutocorrectHelper

  def test_autocorrect_explains_module_state_and_rewrites_flagged_module
    jev { |state, _name| state["module"]&.include?("LONG") ? 0.9 : 0.1 }
    source = "module Role\n  def go = LONG\nend\n"
    clean = "module Role\n  def go = 1\nend\n"
    assert_equal 0, autocorrect(source, sandi_yml: "guidelines:\n  - CohesiveRole\n#{TESTED}") { fenced(clean) }
    assert_includes told, "`module`"
  end
end
