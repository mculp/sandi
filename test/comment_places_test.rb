# frozen_string_literal: true

require_relative "test_helper"

# What a comment is read with, which is the code it is about. A guideline can only judge a comment against the code it
# is sent with, so which code that is decides what Jev can see. Here the guidelines named are asked about every comment
# they read, by a fake Jev on localhost that keeps what it was sent and says no.
module CommentPlacesHelpers
  def setup_tree(source:, names: %w[WhatComment])
    guidelines(*names)
    jev { 0.1 }
    write("lib/a.rb", body: source)
    rubocop_clean(["lib/a.rb"])
  end

  def recorded_requests
    pairs = jev_server.requests.map { |request| [request.body["state"], request.body["questions"].keys.sort] }
    pairs.sort_by { |pair| JSON.generate(pair) }
  end

  def state(comment:, code:) = {"comment" => comment, "code" => code}
end

class CommentPlacesTest < SandiCase
  include CommentPlacesHelpers

  def test_a_comment_above_a_constant_is_about_the_constant
    setup_tree(source: "class Tally\n  # How many there may be.\n  LIMIT = 4\nend\n")
    sandi
    assert_equal [state(comment: "How many there may be.", code: "  LIMIT = 4\n")], asked_states
  end

  def test_a_comment_above_a_require_is_about_the_require
    setup_tree(source: "# Loads what it needs.\nrequire \"json\"\n")
    sandi
    assert_equal [state(comment: "Loads what it needs.", code: "require \"json\"\n")], asked_states
  end

  def test_a_comment_above_a_constant_made_over_several_lines_is_about_all_of_it
    source = "# A count.\nCount = Data.define(:total) do\n  def to_s = total.to_s\nend\n"
    setup_tree(source: source)
    sandi
    assert_equal [state(comment: "A count.", code: source.lines.drop(1).join)], asked_states
  end

  def test_a_comment_above_a_heredoc_is_about_its_text_and_stops_where_it_ends
    setup_tree(source: "# What the tests print.\nTESTS = <<~TEXT\n  one\n  two\nTEXT\nOTHER = 1\n")
    sandi
    assert_equal [state(comment: "What the tests print.", code: "TESTS = <<~TEXT\n  one\n  two\nTEXT\n")], asked_states
  end

  def test_a_directive_between_a_comment_and_the_constant_under_it_does_not_separate_them
    setup_tree(source: "# Counts.\n# rubocop:disable Style/X\nLIMIT = 4\n")
    sandi
    assert_equal [state(comment: "Counts.", code: "LIMIT = 4\n")], asked_states
  end

  def test_a_comment_on_its_own_in_a_class_is_about_the_class
    source = "class Tally\n  def add = 1\n\n  # Floats on its own.\n\n  def total = 2\nend\n"
    setup_tree(source: source)
    sandi
    assert_equal [state(comment: "Floats on its own.", code: source)], asked_states
  end

  def test_a_comment_inside_a_constant_is_about_the_constant
    source = "FINDERS = {\n  # By kind.\n  \"a\" => 1\n}.freeze\n"
    setup_tree(source: source)
    sandi
    assert_equal [state(comment: "By kind.", code: source)], asked_states
  end

  def test_a_comment_inside_a_define_method_block_is_about_the_block
    source = "class Maker\n  define_method(:total) do |items|\n    # Add them up.\n    items.sum\n  end\nend\n"
    setup_tree(source: source)
    sandi
    assert_equal [state(comment: "Add them up.", code: source.lines[1, 4].join)], asked_states
  end

  def test_a_comment_that_no_statement_holds_or_sits_above_is_not_asked_about
    setup_tree(source: "require \"json\"\n\n# Nothing holds this.\n\nrequire \"yaml\"\n")
    sandi
    assert_empty asked_states
  end

  def test_a_block_comment_between_begin_and_end_is_not_asked_about
    setup_tree(source: "=begin\nOld notes.\n=end\nLIMIT = 4\n")
    sandi
    assert_empty asked_states
  end
end

class TrailingCommentsTest < SandiCase
  include CommentPlacesHelpers

  def setup_stale(source) = setup_tree(source: source, names: %w[StaleComment])

  def test_a_comment_after_code_is_about_the_statement_it_follows
    setup_stale("class Tally\n  LIMIT = 4 # most there may be\nend\n")
    sandi
    assert_equal [state(comment: "most there may be", code: "  LIMIT = 4 # most there may be\n")], asked_states
  end

  def test_a_comment_after_code_in_a_method_is_about_the_method
    source = "def total\n  @sum += 1 # by one\n  @sum\nend\n"
    setup_stale(source)
    sandi
    assert_equal [state(comment: "by one", code: source)], asked_states
  end

  def test_a_comment_after_a_def_is_about_the_def
    setup_stale("class Cart\n  def total # the sum\n    1\n  end\n\n  def other = 2\nend\n")
    sandi
    assert_equal [state(comment: "the sum", code: "  def total # the sum\n    1\n  end\n")], asked_states
  end

  def test_a_comment_after_the_end_of_a_def_is_about_the_def
    setup_stale("class Cart\n  def total\n    1\n  end # total\nend\n")
    sandi
    assert_equal [state(comment: "total", code: "  def total\n    1\n  end # total\n")], asked_states
  end

  def test_a_comment_after_the_start_of_a_block_is_about_all_of_it
    source = "Count = Data.define(:total) do # a count\n  def to_s = total.to_s\nend\n"
    setup_stale(source)
    sandi
    assert_equal [state(comment: "a count", code: source)], asked_states
  end

  def test_comments_after_code_on_lines_next_to_each_other_are_each_read_on_their_own
    setup_stale("ONE = 1 # one\nTWO = 2 # two\n")
    sandi
    assert_equal [state(comment: "one", code: "ONE = 1 # one\n"), state(comment: "two", code: "TWO = 2 # two\n")], asked_states
  end

  def test_a_directive_after_code_is_not_a_comment_to_read
    setup_stale("LIMIT = 4 # rubocop:disable Style/X\n")
    sandi
    assert_empty asked_states
  end

  def test_only_stale_comment_is_asked_about_a_comment_after_code
    setup_tree(source: "LIMIT = 4 # most there may be\n", names: %w[WhatComment StaleComment])
    sandi
    assert_equal [[state(comment: "most there may be", code: "LIMIT = 4 # most there may be\n"), %w[StaleComment]]],
                 recorded_requests
  end

  def test_a_project_without_stale_comment_reads_no_comment_after_code
    setup_tree(source: "LIMIT = 4 # most there may be\n")
    sandi
    assert_empty asked_states
  end

  def test_the_baseline_says_stale_comment_is_asked_of_comments_after_code
    setup_tree(source: "LIMIT = 4\n", names: %w[WhatComment StaleComment])
    assert_equal 0, sandi("--update", "--allow-increase")
    counter = JSON.parse(baseline).dig("guidelines", "counter")
    assert_includes counter, "WhatComment, StaleComment asked of comments; StaleComment asked of trailing comments"
  end
end
