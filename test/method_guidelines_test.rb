# frozen_string_literal: true

require "minitest/mock"
require_relative "test_helper"

# Sandi's guidelines about methods: each def put to Jev, here a fake one on localhost, with its source as the state.
# They count in the same ratchet as the rules and the guidelines about comments, and each guideline is asked only about
# the kind of place it reads.
module MethodGuidelinesFixtures
  CART = <<~RUBY
    class Cart
      # The items in the cart.
      def initialize(items)
        @items = items
      end

      def total
        @items.map(&:price).sum
      end
    end
  RUBY
  # What Jev reads about each of the cart's methods: its own source, as though it began its line.
  INITIALIZE = "def initialize(items)\n  @items = items\nend"
  TOTAL = "def total\n  @items.map(&:price).sum\nend"
  CART_WITHOUT_TOTAL = CART.sub("\n  def total\n    @items.map(&:price).sum\n  end\n", "")
  MOVED_CART = "# frozen_string_literal: true\n\n#{CART}"
  FROM_THE_BOOKS = %w[AskForWhat Demeter InjectDependency TypeSwitch FlagParameter NullCheck].freeze
  OWNER_NAME = "def owner_name = @order.owner.name"
  ORDER_FILE = "class Order\n  #{OWNER_NAME}\nend\n"
  GIFT_FILE = "#{OWNER_NAME}\n"
  REPORT = <<~RUBY
    Row = Data.define(:name) do
      def to_s = name
    end

    module Format
      class << self
        def plain(row) = row.to_s
      end

      def self.loud(row) = row.to_s.upcase
    end

    def report(rows)
      rows.map { |row| Format.loud(row) }
    end
  RUBY
  SHOP = <<~RUBY
    Item = Struct.new(:price) { def to_s = price.to_s }
    class Shelf; def size = 3; def empty? = size.zero?; end
    class Basket
      private def subtotal
        @items.sum(&:price)
      end
    end
  RUBY
  DYNAMIC = <<~RUBY
    class Tax
      define_method(:rate) { 0.07 }
      define_method(:total) do |items|
        items.sum
      end
      define_method(:passthrough, &method(:rate))
    end
  RUBY
end

module MethodGuidelinesHelpers
  include MethodGuidelinesFixtures

  def method_matcher(flagged) = ->(state, _name) { flagged.include?(state["method"]) ? 0.9 : 0.1 }
  def setup_cart(*names, yes: []) = guided_tree(files: {"lib/cart.rb" => CART}, names: names, &method_matcher(yes))

  def states = asked_states

  def asked
    pairs = jev_server.requests.map { |request| [request.body["state"], request.body["questions"].keys.sort] }
    pairs.sort_by { |state, _names| JSON.generate(state) }
  end

  def demeter_says(score)
    guidelines("Demeter")
    jev { score }
  end

  def setup_demeter_file(path, content:)
    demeter_says(0.1)
    write(path, body: content)
    rubocop_clean([path])
  end

  def method_states(sources) = sources.map { |source| {"method" => source} }

  def assert_noul(name:, question:)
    assert_equal "noul", question["type"], name
    assert_includes question["instructions"], "`method`", name
    assert_equal %w[false true], question["criteria"].keys.sort, name
    refute question.key?("about"), "#{name}: what a guideline is about is sandi's to know, not Jev's"
  end

  def assert_total_is_worse
    assert_equal 1, sandi
    assert_includes out, "worse: lib/cart.rb Demeter 0 -> 1"
    assert_includes out, "lib/cart.rb:7 Demeter 0.9"
  end
end

class MethodGuidelinesTest < SandiCase
  include MethodGuidelinesHelpers

  def test_a_file_is_parsed_once_however_many_kinds_of_place_are_asked_about
    setup_cart("WhatComment", "Demeter")
    parses = 0
    real = Prism.method(:parse_file)
    Prism.stub(:parse_file, ->(path) { parses += 1; real.call(path) }) { sandi }
    assert_equal 1, parses
  end

  def test_a_method_guideline_is_asked_about_each_method_with_its_source_and_about_nothing_else
    setup_cart("Demeter")
    sandi
    assert_equal [{"method" => INITIALIZE}, {"method" => TOTAL}], states
  end

  def test_every_def_is_asked_about_wherever_it_is_defined
    setup_demeter_file("lib/report.rb", content: REPORT)
    sandi
    sources = ["def plain(row) = row.to_s", "def report(rows)\n  rows.map { |row| Format.loud(row) }\nend",
               "def self.loud(row) = row.to_s.upcase", "def to_s = name"]
    assert_equal(method_states(sources), states)
  end

  def test_a_def_is_sent_as_its_own_source_without_the_code_it_shares_a_line_with
    setup_demeter_file("lib/shop.rb", content: SHOP)
    sandi
    sources = ["def empty? = size.zero?", "def size = 3", "def subtotal\n  @items.sum(&:price)\nend",
               "def to_s = price.to_s"]
    assert_equal(method_states(sources), states)
  end

  def test_a_block_given_to_define_method_is_read_as_a_method_and_a_passed_on_block_is_not
    setup_demeter_file("lib/tax.rb", content: DYNAMIC)
    sandi
    sources = ["define_method(:rate) { 0.07 }", "define_method(:total) do |items|\n  items.sum\nend"]
    assert_equal(method_states(sources), states)
  end

  def test_a_flagged_define_method_block_is_pointed_to_at_its_call
    demeter_says(0.9)
    write("lib/tax.rb", body: DYNAMIC)
    rubocop_clean(["lib/tax.rb"])
    assert_equal 1, sandi
    assert_includes out, "lib/tax.rb:2 Demeter 0.9"
  end

  def test_each_def_counts_even_beside_one_on_its_line_that_reads_the_same
    demeter_says(0.9)
    write("lib/names.rb", body: "class Order; #{OWNER_NAME}; end; class Gift; #{OWNER_NAME}; end\n")
    rubocop_clean(["lib/names.rb"])
    assert_equal 0, sandi("--update", "--allow-increase")
    assert_includes out, "guidelines: 2 (Demeter 2) in 1 of 1 files"
  end

  def test_methods_that_read_the_same_are_asked_about_once_and_each_counts
    demeter_says(0.9)
    write_files("lib/order.rb" => ORDER_FILE, "lib/gift.rb" => GIFT_FILE)
    rubocop_clean(%w[lib/order.rb lib/gift.rb])
    sandi("--update", "--allow-increase")
    assert_equal [{"method" => OWNER_NAME}], states
  end

  def test_methods_that_read_the_same_each_count_in_their_own_file
    demeter_says(0.9)
    write_files("lib/order.rb" => ORDER_FILE, "lib/gift.rb" => GIFT_FILE)
    rubocop_clean(%w[lib/order.rb lib/gift.rb])
    assert_equal 0, sandi("--update", "--allow-increase")
    assert_includes out, "guidelines: 2 (Demeter 2) in 2 of 2 files"
  end

  def test_a_method_jev_says_yes_to_counts_against_its_file
    setup_cart("Demeter", yes: [TOTAL])
    assert_equal 0, sandi("--update", "--allow-increase")
    assert_includes out, "guidelines: 1 (Demeter 1) in 1 of 1 files"
    assert_equal({"lib/cart.rb" => {"Demeter" => 1}}, JSON.parse(baseline).dig("guidelines", "counts"))
  end

  def test_every_question_about_a_method_goes_in_one_request_and_each_yes_counts
    setup_cart("AskForWhat", "Demeter", yes: [TOTAL])
    sandi("--update", "--allow-increase")
    both = %w[AskForWhat Demeter]
    assert_equal [[{"method" => INITIALIZE}, both], [{"method" => TOTAL}, both]], asked
    assert_includes out, "guidelines: 2 (AskForWhat 1, Demeter 1) in 1 of 1 files"
  end

  def test_guidelines_about_comments_and_about_methods_are_each_asked_only_about_their_own_places
    setup_cart("WhatComment", "Demeter")
    sandi
    comment = {"comment" => "The items in the cart.", "code" => "  def initialize(items)\n    @items = items\n  end\n"}
    expected = [[comment, %w[WhatComment]], [{"method" => INITIALIZE}, %w[Demeter]], [{"method" => TOTAL}, %w[Demeter]]]
    assert_equal expected, asked
  end
end

class MethodGuidelinesRatchetTest < SandiCase
  include MethodGuidelinesHelpers

  def test_a_new_method_jev_says_yes_to_fails_and_is_pointed_to_at_its_def
    setup_cart("Demeter", yes: [TOTAL])
    write("lib/cart.rb", body: CART_WITHOUT_TOTAL)
    assert_equal 0, sandi("--update", "--allow-increase")
    write("lib/cart.rb", body: CART)
    assert_total_is_worse
  end

  def test_a_method_that_only_moves_is_not_asked_about_again
    setup_cart("Demeter")
    sandi
    write("lib/cart.rb", body: MOVED_CART)
    sandi
    assert_equal 2, jev_server.requests.size
  end

  def test_a_method_whose_source_changes_is_asked_about_again
    setup_cart("Demeter")
    sandi
    write("lib/cart.rb", body: CART.sub("map(&:price).sum", "sum(&:price)"))
    sandi
    assert_equal({"method" => "def total\n  @items.sum(&:price)\nend"}, jev_server.last_state)
  end

  def test_a_method_longer_than_a_class_is_sent_up_to_a_class_worth_of_lines
    setup_demeter_file("lib/long.rb", content: "def long\n#{"  step\n" * 120}end\n")
    sandi
    assert_equal [{"method" => "def long\n#{"  step\n" * 99}"}], states
  end

  def test_the_baseline_says_which_guidelines_were_asked_of_comments_and_which_of_methods
    setup_cart("WhatComment", "StaleComment", "Demeter")
    assert_equal 0, sandi("--update", "--allow-increase")
    counter = JSON.parse(baseline).dig("guidelines", "counter")
    assert_includes counter, "WhatComment, StaleComment asked of comments"
    assert_includes counter, "Demeter asked of methods"
  end

  def test_the_method_guidelines_from_the_books_can_each_be_turned_on
    setup_cart(*FROM_THE_BOOKS)
    assert_equal 0, sandi
    assert_equal [[{"method" => INITIALIZE}, FROM_THE_BOOKS.sort], [{"method" => TOTAL}, FROM_THE_BOOKS.sort]], asked
  end

  def test_each_method_guideline_asks_a_noul_question_about_the_method_with_criteria_for_yes_and_no
    setup_cart(*FROM_THE_BOOKS)
    sandi
    refute_empty jev_server.requests
    jev_server.requests.first.body["questions"].each { |name, question| assert_noul(name: name, question: question) }
  end
end
