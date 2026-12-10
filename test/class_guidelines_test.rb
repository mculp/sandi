# frozen_string_literal: true

require "minitest/mock"
require_relative "test_helper"

# Fixtures and helpers for the new method, class, and subclass guidelines.
module ClassGuidelinesFixtures
  EXTRA_METHOD_GUIDELINES = %w[HiddenStructure OneJob ConceptName].freeze
  CLASS_GUIDELINES = %w[OneResponsibility EmbeddedType PrimitiveConcept].freeze

  GEAR = <<~RUBY
    class Gear
      def initialize(chainring:, cog:)
        @chainring, @cog = chainring, cog
      end

      class << self
        def standard = new(chainring: 52, cog: 11)
      end

      def ratio = @chainring / @cog.to_f
    end
  RUBY

  NESTED = <<~RUBY
    module Shop
      class Cart
        class Line
          def price = 1
        end
      end
    end
  RUBY

  PARENT = <<~RUBY
    module Shop
      class Bike
        def size = "M"
      end
    end
  RUBY

  CHILD = <<~RUBY
    module Shop
      class RoadBike < Bike
        def tape = "red"
      end

      class CustomError < StandardError
      end
    end
  RUBY
end

module ClassGuidelinesHelpers
  include ClassGuidelinesFixtures

  def setup_project(files:, names:, score: 0.1) = guided_tree(files: files, names: names) { score }

  def assert_noul_question(name:, question:, token:)
    assert_equal "noul", question["type"], name
    assert_includes question["instructions"], token, name
    assert_equal %w[false true], question["criteria"].keys.sort, name
    refute question.key?("about"), name
  end

  def assert_parse_count(expected)
    parses = 0
    real = Prism.method(:parse_file)
    Prism.stub(:parse_file, ->(path) { parses += 1; real.call(path) }) { yield }
    assert_equal expected, parses
  end
end

class ExtraMethodAndClassGuidelinesTest < SandiCase
  include ClassGuidelinesHelpers

  def test_new_method_guidelines_can_be_turned_on_and_ask_noul_questions
    setup_project(files: {"lib/gear.rb" => GEAR}, names: EXTRA_METHOD_GUIDELINES)
    assert_equal 0, sandi
    refute_empty jev_server.requests
    jev_server.requests.first.body["questions"].each { |name, q| assert_noul_question(name: name, question: q, token: "`method`") }
  end

  def test_class_guidelines_read_each_class_without_counting_singleton_class_separately
    setup_project(files: {"lib/gear.rb" => GEAR}, names: CLASS_GUIDELINES)
    assert_equal 0, sandi
    assert_equal [{"class" => GEAR.chomp}], asked_states
    jev_server.requests.first.body["questions"].each { |name, q| assert_noul_question(name: name, question: q, token: "`class`") }
  end

  def test_nested_classes_are_each_read_deindented
    setup_project(files: {"lib/cart.rb" => NESTED}, names: %w[OneResponsibility])
    assert_equal 0, sandi
    cart = "class Cart\n  class Line\n    def price = 1\n  end\nend"
    line = "class Line\n  def price = 1\nend"
    assert_equal [{"class" => cart}, {"class" => line}], asked_states
  end

  def test_a_class_longer_than_the_limit_stops_at_a_class_worth_of_lines
    long = "class Big\n#{"  def m = 1\n" * 120}end\n"
    setup_project(files: {"lib/big.rb" => long}, names: %w[OneResponsibility])
    assert_equal 0, sandi
    assert_equal Sandi::Source::LINES, asked_states.first["class"].lines.size
  end

  def test_class_guideline_ratchets_and_baseline_pluralizes_classes
    setup_project(files: {"lib/gear.rb" => GEAR}, names: %w[OneResponsibility], score: 0.9)
    assert_equal 1, sandi
    assert_includes out, "lib/gear.rb:1 OneResponsibility 0.9"
    assert_equal 0, sandi("--update", "--allow-increase")
    assert_includes JSON.parse(baseline).dig("guidelines", "counter"), "OneResponsibility asked of classes"
  end
end

class SubclassGuidelinesTest < SandiCase
  include ClassGuidelinesHelpers

  def test_subclass_guideline_sends_class_and_resolved_superclass_and_skips_external
    setup_project(files: {"lib/bike.rb" => PARENT, "lib/road_bike.rb" => CHILD}, names: %w[SharingSubclass])
    assert_equal 0, sandi
    expected = [{"class" => "class RoadBike < Bike\n  def tape = \"red\"\nend",
                 "superclass" => "class Bike\n  def size = \"M\"\nend"}]
    assert_equal expected, asked_states
  end

  def test_sharing_subclass_asks_a_noul_question_and_baseline_pluralizes_subclasses
    setup_project(files: {"lib/bike.rb" => PARENT, "lib/road_bike.rb" => CHILD}, names: %w[SharingSubclass])
    assert_equal 0, sandi("--update", "--allow-increase")
    question = jev_server.requests.first.body.dig("questions", "SharingSubclass")
    assert_noul_question(name: "SharingSubclass", question: question, token: "`superclass`")
    assert_includes JSON.parse(baseline).dig("guidelines", "counter"), "SharingSubclass asked of subclasses"
  end

  def test_changing_the_superclass_asks_jev_again
    setup_project(files: {"lib/bike.rb" => PARENT, "lib/road_bike.rb" => CHILD}, names: %w[SharingSubclass])
    sandi
    write("lib/bike.rb", body: PARENT.sub('"M"', '"L"'))
    sandi
    assert_equal 2, jev_server.requests.size
  end

  def test_each_file_is_parsed_once_across_comments_methods_classes_and_subclasses
    setup_project(files: {"lib/bike.rb" => PARENT, "lib/road_bike.rb" => CHILD},
                  names: %w[WhatComment Demeter OneResponsibility SharingSubclass])
    assert_parse_count(2) { sandi }
  end
end
