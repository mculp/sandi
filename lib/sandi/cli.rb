# frozen_string_literal: true

require_relative "errors"
require_relative "factory"

module Sandi
  # The sandi command: reads the flags, coordinates the factory's collaborators, and answers with an exit status: 0
  # when no count rose, 1 when one did, 2 when it could not count or was misused.
  class CLI
    USAGE = "usage: sandi [--autocorrect] [--update [--allow-increase]]"
    FLAGS = %w[--autocorrect --update --allow-increase].freeze
    NEEDS_TESTS = "autocorrect needs a test command, so that a rewrite is kept only if the tests still pass. Add one to " \
                  ".sandi.yml, as in autocorrect: {test: bundle exec rake test}"

    # The project measured is the one sandi runs in: its .rubocop.yml says what to look at, its .sandi.yml which
    # guidelines to judge and how to autocorrect, and its baseline what is allowed.

    def initialize(argv, root: Dir.pwd, out: $stdout, err: $stderr)
      @argv, @root, @out, @err = argv, root, out, err
    end

    def call
      return help if argv.intersect?(%w[-h --help])
      return complain(USAGE) unless usable?
      execute_command
    rescue Error => error
      complain(error.message)
    end

    private

    attr_reader :argv, :root, :out, :err

    def factory = @factory ||= Factory.for(root: root, out: out)
    def reporter = @reporter ||= factory.build_reporter

    def execute_command
      autocorrect if autocorrect?
      ratchet = factory.build_ratchet(prune: update?)
      update? ? finish_update(ratchet) : finish_check(ratchet)
    end

    def finish_check(ratchet)
      reporter.print_changes(ratchet: ratchet, verdict: ratchet.verdict)
      reporter.print_closing(ratchet.verdict)
      ratchet.verdict.failed? ? 1 : 0
    end

    def finish_update(ratchet)
      reporter.print_changes(ratchet: ratchet, verdict: ratchet.verdict)
      return refuse_update unless can_write?(ratchet.verdict)
      ratchet.write_baseline
      confirm_saved
    end

    def confirm_saved
      reporter.report_saved
      0
    end

    def refuse_update
      reporter.print_refusal
      1
    end

    def can_write?(verdict) = !verdict.failed? || allow_increase?

    def usable? = (argv - FLAGS).empty? && (update? || !allow_increase?)
    def autocorrect? = argv.include?("--autocorrect")
    def update? = argv.include?("--update")
    def allow_increase? = argv.include?("--allow-increase")

    # The files that count against a rule or a guideline, rewritten by the models .sandi.yml names where a rewrite
    # checks out. Jev judges the rewrites with a record that is never pruned: a rewrite thrown away puts its file back,
    # and the answers that file goes back to must still be there.
    def autocorrect
      how = verified_autocorrect_settings
      judging = factory.build_judge(prune: false)
      factory.build_autocorrect(how: how, judging: judging).call
      out.puts(judging.spent) if judging.asked?
    end

    def verified_autocorrect_settings
      how = factory.autocorrect_settings
      raise Error, NEEDS_TESTS unless how.test
      first = factory.primary_rewriter(how)
      raise Error, "autocorrect asks #{first.description}, and #{first.unready}" unless first.ready?
      how
    end

    def help
      out.puts(USAGE)
      0
    end

    def complain(message)
      err.puts(message)
      2
    end
  end
end
