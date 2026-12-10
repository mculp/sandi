# frozen_string_literal: true

require_relative "autocorrect"
require_relative "baseline"
require_relative "checks"
require_relative "entry_points"
require_relative "guidelines"
require_relative "jev"
require_relative "judge"
require_relative "judgments"
require_relative "offenses"
require_relative "places"
require_relative "ratchet"
require_relative "rubocop"
require_relative "rules"
require_relative "settings"

module Sandi
  # Factory that wires together sandi's counters, judge, ratchet and autocorrect collaborators for a project root.
  class Factory
    BASELINE = ".sandi-baseline.json"
    JUDGMENTS = ".sandi-judgments.json"
    SETTINGS = ".sandi.yml"

    def self.for(root:, out:) = new(root: root, out: out)

    def initialize(root:, out:)
      @root, @out = root, out
    end

    def build_settings = @build_settings ||= Settings.new(File.join(root, SETTINGS))
    def build_baseline = @build_baseline ||= Baseline.new(File.join(root, BASELINE))
    def build_reporter = Reporter.new(out: out)
    def autocorrect_settings = build_settings.autocorrect
    def primary_rewriter(how) = build_rewriters(how).first
    def build_judge(prune:) = Judge.new(jev: Jev.new, judgments: Judgments.new(File.join(root, JUDGMENTS), prune: prune))
    def build_ratchet(prune:) = Ratchet.new(counters: build_counters(build_judge(prune: prune)), baseline: build_baseline)

    def build_autocorrect(how:, judging:)
      store = FileStore.new(root: root)
      runner = TestRunner.new(root: root, command: how.test)
      checks = Checks.new(store: store, rules: -> { build_counters(judging) }, runner: runner)
      Autocorrect.new(rewriters: build_rewriters(how), checks: checks, out: out, store: store)
    end

    def build_rewriters(how)
      instructions = Instructions.new(build_settings.guidelines, rules: build_settings.rules).to_s
      how.models.map { |model| Rewriter.new(model, instructions: instructions) }
    end

    private

    attr_reader :root, :out

    def build_counters(judge)
      offenses = Offenses.new(Rubocop.new(root).report)
      places = Places.new(offenses.paths, root: root)
      [offenses, EntryPoints.new(offenses.paths, root: root), *build_rules(places), *build_guidelines(places: places, judge: judge)]
    end

    def build_rules(places)
      chosen = build_settings.rules
      chosen.empty? ? [] : [Rules.new(rules: chosen, places: places, baseline: build_baseline.tally(Rules::NAME))]
    end

    def build_guidelines(places:, judge:)
      chosen = build_settings.guidelines
      return [] if chosen.empty?
      [Guidelines.new(guidelines: chosen, places: places, judge: judge, baseline: build_baseline.tally(Guidelines::NAME))]
    end
  end
end
