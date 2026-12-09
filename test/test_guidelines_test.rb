# frozen_string_literal: true

require_relative "autocorrect_helper"
require_relative "test_helper"

# Fixtures and helpers for test-level guidelines (TestsHow, POODR chapter 9).
module TestGuidelinesFixtures
  GEAR = <<~RUBY
    module Shop
      class Gear
        def ratio = 2
      end
    end
  RUBY

  MINITEST = <<~RUBY
    class GearTest < Minitest::Test
      def setup = (@gear = Shop::Gear.new)

      def test_ratio
        assert_equal 2, @gear.ratio
      end
    end
  RUBY

  RSPEC = <<~RUBY
    RSpec.describe Shop::Gear do
      it "returns the ratio" do
        expect(described_class.new.ratio).to eq(2)
      end

      specify "is positive" do
        expect(described_class.new.ratio).to be > 0
      end
    end
  RUBY

  ORPHAN_TEST = <<~RUBY
    class MissingSubjectTest < Minitest::Test
      def test_something = assert(true)
    end
  RUBY
end

module TestGuidelinesHelpers
  include TestGuidelinesFixtures

  def asked_states
    @jev.requests.map { |request| request.body["state"] }.sort_by { |state| JSON.generate(state) }
  end

  def setup_tested(files, score: 0.1)
    guidelines("TestsHow")
    jev { score }
    files.each { |path, source| write(path, source) }
    rubocop_reports(files.transform_values { [] })
  end
  def ask_and_clear
    sandi
    @jev.requests.clear
  end
end

class TestGuidelinesTest < SandiCase
  include TestGuidelinesHelpers

  def test_minitest_methods_are_sent_with_their_class_under_test_and_helpers_are_skipped
    setup_tested({"lib/gear.rb" => GEAR, "test/gear_test.rb" => MINITEST})
    assert_equal 0, sandi
    expected = [{"test" => "def test_ratio\n  assert_equal 2, @gear.ratio\nend",
                 "code" => "class Gear\n  def ratio = 2\nend"}]
    assert_equal expected, asked_states
  end

  def test_rspec_it_and_specify_blocks_are_sent_with_the_described_class
    setup_tested({"lib/gear.rb" => GEAR, "spec/gear_spec.rb" => RSPEC})
    assert_equal 0, sandi
    assert_equal 2, asked_states.size
    assert(asked_states.all? { |state| state["code"] == "class Gear\n  def ratio = 2\nend" })
  end

  def test_tests_without_a_matching_class_in_the_project_are_skipped
    setup_tested({"test/missing_test.rb" => ORPHAN_TEST})
    assert_equal 0, sandi
    assert_empty @jev.requests
  end

  def test_tests_how_asks_a_noul_question_and_ratchets_against_the_test_file
    setup_tested({"lib/gear.rb" => GEAR, "test/gear_test.rb" => MINITEST}, score: 0.9)
    assert_equal 1, sandi
    assert_includes @out, "test/gear_test.rb:4 TestsHow 0.9"
    assert_equal 0, sandi("--update", "--allow-increase")
    assert_includes JSON.parse(baseline).dig("guidelines", "counter"), "TestsHow asked of tests"
  end

  def test_changing_the_class_under_test_asks_jev_about_the_test_again
    setup_tested({"lib/gear.rb" => GEAR, "test/gear_test.rb" => MINITEST})
    ask_and_clear
    write("lib/gear.rb", GEAR.sub("2", "3"))
    sandi
    assert_equal 1, @jev.requests.size
  end

  def test_prefix_test_class_and_file_name_fallback_resolve_the_subject
    setup_tested({"lib/gear.rb" => GEAR, "test/gear_test.rb" => "class TestGear\n  def test_a = 1\nend\n",
                  "test/shop/gear_spec.rb" => "describe 'ratio' do\n  it('works') { 1 }\nend\n"})
    assert_equal 0, sandi
    assert_equal 2, asked_states.size
  end
end

class AutocorrectClassGuidelineTest < SandiCase
  include AutocorrectHelper

  def test_autocorrect_explains_class_superclass_and_test_states_when_guidelines_are_on
    jev { |state, _name| state["class"]&.include?("LONG") ? 0.9 : 0.1 }
    source = "class Box\n  def total = LONG\nend\n"
    assert_equal 0, autocorrect(source, sandi_yml: "guidelines:\n  - OneResponsibility\n#{TESTED}") { fenced("class Box\n  def total = 1\nend\n") }
    assert_includes told, "`superclass`"
    assert_includes asked.first, 'line 1: OneResponsibility: "class Box":'
  end
end
