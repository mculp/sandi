# frozen_string_literal: true

require "minitest/mock"
require_relative "test_helper"

# Sandi's guidelines: comments put to Jev, here a fake one on localhost, and counted in the same ratchet as the rules.
# A ratchet has to count the same tree the same way every time, so what decides a count, and what it costs, matters.
module GuidelinesFixtures
  COUNTER = <<~RUBY
    class Counter
      # Adds one to the count.
      def add
        @count += 1
      end
    end
  RUBY

  COUNTER_WITHOUT_COMMENT = COUNTER.sub("  # Adds one to the count.\n", "")
  ADD_METHOD = "  def add\n    @count += 1\n  end\n"
  DECLINES_TWO = proc { |state, _name| state["comment"] == "Returns 2." ? nil : 0.1 }

  TALLY = <<~RUBY
    # frozen_string_literal: true
    # rubocop:disable Metrics/MethodLength

    # Loads what it needs.
    require "json"

    # A count of what a file breaks.
    class Tally
      # How many there may be.
      LIMIT = 4

      # Adds one to the total.
      def add
        # Bump the total.
        @total += 1 # by one
      end

      # Floats on its own.

      def total = @total
    end
  RUBY

  TALLY_READ = ["A count of what a file breaks.", "Adds one to the total.", "Bump the total.", "Floats on its own.",
                "How many there may be.", "Loads what it needs."].freeze

  CART = <<~RUBY
    class Cart
      # rubocop:disable Metrics/AbcSize
      # Sums the cart, before tax.
      # rubocop:disable Metrics/MethodLength
      def total = @items.sum(&:price)

      # rubocop:disable Metrics/AbcSize
      def count = @items.size
    end
  RUBY
end

module GuidelinesSupport
  include GuidelinesFixtures

  def judgments = JSON.parse(File.read(File.join(root, ".sandi-judgments.json")))
  def asked = jev_server.asked_comments
  def asked_codes = jev_server.asked_codes

  def setup_counter(body: COUNTER)
    write("lib/counter.rb", body: body)
    rubocop_clean(["lib/counter.rb"])
  end

  def setup_flagged_counter(body: COUNTER)
    guidelines("WhatComment")
    jev_says_yes_to("Adds one to the count.")
    setup_counter(body: body)
  end

  def setup_clean_counter = guided_tree(files: {"lib/counter.rb" => COUNTER}, names: %w[WhatComment]) { 0.1 }

  def setup_flagged_baseline
    setup_flagged_counter
    sandi("--update", "--allow-increase")
  end

  def counter_judged_by(*names)
    guidelines(*names)
    jev_says_yes_to("Adds one to the count.")
    setup_counter
  end

  def setup_source(path, body:)
    write(path, body: body)
    rubocop_clean([path])
  end

  def replace_counter(from:, to:)
    write("lib/counter.rb", body: COUNTER.sub(from, to))
  end

  def numbered_methods(count)
    (1..count).map { |number| "# Returns #{number}.\ndef number#{number} = #{number}\n" }.join("\n")
  end

  def setup_numbers(count)
    write("lib/many.rb", body: numbered_methods(count))
    rubocop_clean(["lib/many.rb"])
  end

  def method_with_comment(lines:, comment_line:)
    body = Array.new(lines - 2) { |index| "  total += #{index + 1}\n" }
    body[comment_line - 2] = "  # Totals the cart.\n"
    ["def long\n", *body, "end\n"].join
  end

  def setup_commented_method(at:)
    guidelines("WhatComment")
    jev_says_yes_to("Totals the cart.")
    write("lib/long.rb", body: method_with_comment(lines: 153, comment_line: at))
    rubocop_clean(["lib/long.rb"])
  end

  def setup_tally_script
    script("bin/tally", body: TALLY)
    rubocop_clean(["bin/tally"])
  end

  def setup_cart
    guidelines("WhatComment")
    jev_says_yes_to("Sums the cart, before tax.")
    write("lib/cart.rb", body: CART)
    rubocop_clean(["lib/cart.rb"])
  end
end

class GuidelinesTest < SandiCase
  include GuidelinesSupport

  def test_guidelines_are_off_unless_the_project_names_them
    jev_says_yes_to("Adds one to the count.")
    write("lib/counter.rb", body: COUNTER)
    setup_baseline("lib/counter.rb" => [])
    assert_empty jev_server.requests
    refute_includes baseline, "guidelines"
  end

  def test_a_comment_jev_says_yes_to_counts_against_its_file
    setup_flagged_counter
    assert_equal 0, sandi("--update", "--allow-increase")
    assert_includes out, "guidelines: 1 (WhatComment 1) in 1 of 1 files"
    assert_equal({"lib/counter.rb" => {"WhatComment" => 1}}, JSON.parse(baseline).dig("guidelines", "counts"))
  end

  def test_a_comment_counts_when_jev_is_at_least_70_percent_sure
    guidelines("WhatComment")
    jev { |state, _name| state["comment"] == "Seven." ? 0.7 : 0.69 }
    write("lib/numbers.rb", body: "# Seven.\ndef seven = 7\n\n# Six.\ndef six = 6\n")
    setup_baseline("lib/numbers.rb" => [])
    assert_includes out, "guidelines: 1 (WhatComment 1) in 1 of 1 files"
  end

  def test_a_new_comment_jev_says_yes_to_fails_and_is_pointed_to
    setup_flagged_counter(body: COUNTER_WITHOUT_COMMENT)
    assert_equal 0, sandi("--update", "--allow-increase")
    write("lib/counter.rb", body: COUNTER)
    assert_equal 1, sandi
  end

  def test_a_new_comment_failure_names_file_and_line
    setup_flagged_counter(body: COUNTER_WITHOUT_COMMENT)
    sandi("--update", "--allow-increase")
    write("lib/counter.rb", body: COUNTER)
    sandi
    assert_includes out, "lib/counter.rb:2 WhatComment 0.9"
  end

  def test_a_rerun_asks_jev_nothing_and_counts_what_it_said_before_even_if_it_would_now_say_otherwise
    setup_flagged_counter
    assert_equal 1, sandi
    jev_says_yes_to
    assert_equal 1, sandi
    assert_empty jev_server.requests
  end

  def test_a_comment_is_asked_about_again_when_the_code_under_it_changes
    setup_clean_counter
    sandi
    replace_counter(from: "+= 1", to: "+= 2")
    sandi
    assert_equal ["Adds one to the count.", "Adds one to the count."], asked
  end

  def test_without_a_key_the_recorded_answers_still_count
    setup_flagged_counter
    assert_equal 0, sandi("--update", "--allow-increase")
    assert_equal 0, sandi(key: nil)
    assert_includes out, "guidelines: 1 (WhatComment 1) in 1 of 1 files"
    refute_includes out, "lib/counter.rb:2"
  end

  def test_the_summary_says_what_asking_jev_took
    setup_clean_counter
    sandi
    assert_includes out, "asked Jev (typesafe/jev-1.14) through OpenRouter 1 of 1 questions"
    assert_includes out, "120 input tokens"
  end
end

class GuidelinesReadingTest < SandiCase
  include GuidelinesSupport

  def test_only_the_comments_a_reader_reads_are_asked_about
    guidelines("WhatComment")
    jev_says_yes_to
    setup_tally_script
    sandi
    assert_equal TALLY_READ, asked.sort
  end

  def test_a_directive_beside_a_comment_is_left_out_of_it_but_does_not_separate_it_from_its_def
    setup_cart
    assert_equal 1, sandi
    state = {"comment" => "Sums the cart, before tax.", "code" => "  def total = @items.sum(&:price)\n"}
    assert_equal [state], jev_server.requests.map { |request| request.body["state"] }
    assert_includes out, "lib/cart.rb:3 WhatComment 0.9"
  end

  def test_a_comment_deep_in_a_long_method_is_asked_with_the_lines_around_it
    setup_commented_method(at: 122)
    sandi
    assert_includes asked_codes.first, "# Totals the cart."
    assert_equal Sandi::Source::LINES, asked_codes.first.lines.size
  end

  def test_a_comment_near_the_end_of_a_long_method_is_asked_with_its_last_lines
    setup_commented_method(at: 150)
    sandi
    assert_includes asked_codes.first, "# Totals the cart."
    assert_equal "end\n", asked_codes.first.lines.last
    assert_equal Sandi::Source::LINES, asked_codes.first.lines.size
  end

  def test_a_comment_near_the_top_of_a_long_method_is_asked_with_its_first_lines
    setup_commented_method(at: 5)
    sandi
    assert_equal "def long\n", asked_codes.first.lines.first
    assert_includes asked_codes.first, "# Totals the cart."
    assert_equal Sandi::Source::LINES, asked_codes.first.lines.size
  end

  def test_jev_is_asked_with_the_key_the_pinned_model_and_the_comment_with_the_definition_it_documents
    setup_clean_counter
    sandi
    request = jev_server.requests.first
    assert_equal ["Bearer test-key", "typesafe/jev-1.14"], [request.authorization, request.body["model"]]
    assert_equal({"comment" => "Adds one to the count.", "code" => ADD_METHOD}, request.body["state"])
  end

  def test_a_comment_inside_a_method_is_asked_about_with_the_whole_method
    guidelines("WhatComment")
    jev_says_yes_to
    setup_source("lib/total.rb", body: "def total(items)\n  # Add them up.\n  items.sum\nend\n")
    sandi
    assert_equal "def total(items)\n  # Add them up.\n  items.sum\nend\n", asked_codes.first
  end

  def test_every_question_about_a_comment_goes_in_one_request_and_each_yes_counts
    counter_judged_by("WhatComment", "StaleComment")
    sandi
    assert_equal [%w[StaleComment WhatComment]], jev_server.requests.map { |request| request.body["questions"].keys.sort }
    assert_includes out, "guidelines: 2 (StaleComment 1, WhatComment 1) in 1 of 1 files"
  end
end

class GuidelinesFailureTest < SandiCase
  include GuidelinesSupport

  def test_more_comments_than_are_asked_at_once_are_all_asked
    guidelines("WhatComment")
    jev { 0.9 }
    setup_numbers(20)
    sandi
    assert_equal 20, jev_server.requests.size
  end

  def test_the_key_of_each_judgment_is_worked_out_once
    guidelines("WhatComment")
    jev { 0.1 }
    setup_numbers(3)
    digests = count_digests { sandi }
    assert_equal 3, digests
  end

  def test_answers_jev_gave_before_it_failed_are_kept_for_the_next_run
    guidelines("WhatComment")
    jev(statuses: [200] * Sandi::Judge::AT_ONCE + [401]) { 0.1 }
    setup_numbers(Sandi::Judge::AT_ONCE + 1)
    assert_equal 2, sandi
    assert_equal Sandi::Judge::AT_ONCE, judgments.size
  end

  def test_answers_to_the_other_requests_asked_at_once_are_kept_when_one_fails
    guidelines("WhatComment")
    jev(&DECLINES_TWO)
    setup_numbers(3)
    assert_equal 2, sandi
    assert_equal 2, judgments.size
  end

  def test_answers_sandi_cannot_save_mean_it_could_not_count
    setup_clean_counter
    read_only(".sandi-judgments.json", body: "{}\n")
    assert_equal 2, sandi
    assert_includes err, ".sandi-judgments.json"
  end

  def test_when_asking_fails_and_saving_fails_too_the_failure_to_ask_is_the_one_reported
    guidelines("WhatComment")
    jev(&DECLINES_TWO)
    setup_numbers(2)
    read_only(".sandi-judgments.json", body: "{}\n")
    assert_equal 2, sandi
  end

  def test_an_answer_without_a_noul_means_sandi_could_not_count
    setup_clean_counter
    jev { nil }
    assert_equal 2, sandi
    assert_includes err, "did not answer WhatComment"
  end

  def test_a_noul_that_is_not_a_number_means_sandi_could_not_count
    setup_clean_counter
    jev { "0.9" }
    assert_equal 2, sandi
    assert_includes err, "did not answer WhatComment"
  end

  def test_a_reply_that_is_not_a_json_object_means_sandi_could_not_count
    setup_clean_counter
    jev(replies: [nil]) { 0.1 }
    assert_equal 2, sandi
    assert_includes err, "answered in a way sandi can't read"
  end

  def test_a_reply_that_is_not_http_means_sandi_could_not_count
    setup_clean_counter
    jev(statuses: ["???"]) { 0.1 }
    assert_equal 2, sandi
    assert_includes err, "answered in a way sandi can't read"
  end

  private

  def count_digests
    count = 0
    real = Digest::SHA256.method(:hexdigest)
    Digest::SHA256.stub(:hexdigest, ->(text) { count += 1; real.call(text) }) { yield }
    count
  end
end

class GuidelinesAskingTest < SandiCase
  include GuidelinesSupport

  def test_a_jev_url_without_a_path_is_asked_at_its_root
    setup_flagged_counter
    assert_equal 1, sandi(url: jev_server.url.delete_suffix("/api/v1/systemone"))
    assert_includes out, "guidelines: 1 (WhatComment 1) in 1 of 1 files"
  end

  def test_without_a_key_a_comment_not_yet_judged_leaves_the_baseline_as_it_is_and_says_why
    setup_flagged_baseline
    before = baseline
    replace_counter(from: "Adds one", to: "Adds two")
    assert_equal 0, sandi("--update", key: nil)
    assert_equal before, baseline
  end

  def test_a_key_jev_refuses_means_sandi_could_not_count
    setup_clean_counter
    jev(statuses: [401]) { 0.1 }
    assert_equal 2, sandi
    assert_includes err, "401"
  end

  def test_a_busy_jev_is_asked_again
    setup_clean_counter
    jev(statuses: [529]) { 0.9 }
    assert_equal 1, sandi
    assert_equal 2, jev_server.requests.size
    assert_includes out, "guidelines: 1 (WhatComment 1) in 1 of 1 files"
  end

  def test_a_guideline_sandi_does_not_have_is_misuse_and_the_ones_it_has_are_named
    guidelines("WhatCommnet")
    setup_rubocop("lib/a.rb" => [])
    assert_equal 2, sandi
    assert_includes err, "WhatCommnet"
    assert_includes err, "WhatComment, StaleComment"
  end

  def test_a_check_keeps_answers_the_tree_no_longer_uses_and_an_update_drops_them
    setup_clean_counter
    sandi("--update")
    write("lib/counter.rb", body: COUNTER_WITHOUT_COMMENT)
    assert_equal 0, sandi
    assert_equal 1, judgments.size
  end

  def test_an_update_drops_answers_the_tree_no_longer_uses
    setup_clean_counter
    sandi("--update")
    write("lib/counter.rb", body: COUNTER_WITHOUT_COMMENT)
    assert_equal 0, sandi("--update")
    assert_empty judgments
  end
end
