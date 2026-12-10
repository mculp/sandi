# frozen_string_literal: true

require_relative "repair_log"
require_relative "rewriter"

module Sandi
  # Attempts to repair one offending file by asking each rewriter up to TRIES times and keeping each improvement that
  # passes Checks. Restores the latest kept source on exit.
  class Repair
    TRIES = 3

    def initialize(path:, store:, checks:, out:)
      @path, @store, @checks, @log = path, store, checks, build_log(path: path, out: out)
      @source, @counts, @problems = store.read(path), checks.counts(path), checks.problems(path)
      @kept = false
    end

    def clean? = counts.empty?
    def partly? = kept && !clean?

    def call(rewriters) = preserving_source { run(rewriters) }

    private

    attr_reader :path, :store, :checks, :log
    attr_accessor :source, :counts, :problems, :kept, :why, :rewriter

    def build_log(path:, out:) = RepairLog.new(path: path, out: out)

    def preserving_source
      yield
    ensure
      restore
    end

    def run(rewriters)
      log.start(counts)
      rewriters.each { |model| ask(model) }
      report_incomplete unless clean?
    end

    def report_incomplete = (partly? ? log.partly_fixed(counts.values.sum) : log.not_fixed)

    def restore
      store.write(path: path, text: source)
      checks.reset
    end

    def ask(model)
      self.rewriter, self.why = model, nil
      TRIES.times { |index| attempt(index + 1) unless clean? }
    end

    def attempt(number)
      stage_rewrite
      verify
      conclude_try(number)
    end

    def stage_rewrite
      rewriter.request_rewrite(build_brief)
      write_candidate(rewriter.last_code)
    rescue Rewriter::Unusable => unusable
      self.why = unusable.message
    end

    def write_candidate(text)
      self.why = nil
      store.write(path: path, text: text)
      checks.reset
    end

    def verify = (self.why ||= checks.verdict(path: path, before: counts, original: source))

    def conclude_try(number)
      return log.rejected(model: rewriter.model, number: number, why: why) if why
      log.kept(model: rewriter.model, number: number, from: counts.values.sum, to: checks.counts(path).values.sum)
      keep
    end

    def build_brief = Rewriter::Brief.new(path: path, source: source, problems: problems, why: why)

    def keep
      self.source, self.counts, self.problems, self.kept = store.read(path), checks.counts(path), checks.problems(path), true
    end
  end
end
