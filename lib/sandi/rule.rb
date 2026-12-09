# frozen_string_literal: true

require_relative "errors"
require_relative "rules/argument_order"
require_relative "rules/avoid_super"
require_relative "rules/hide_instance_variables"

module Sandi
  # An opt-in deterministic rule from Sandi Metz's books that Prism can count exactly, without RuboCop or an API key.
  class Rule
    Finding = Data.define(:file, :line, :rule, :message) do
      def counts_against = [file, rule]
      def pointer = "  #{file}:#{line} #{rule}"
      def problem = "line #{line}: #{rule}: #{message}"
    end

    CATALOG = [
      RulesCatalog::HideInstanceVariables,
      RulesCatalog::ArgumentOrder,
      RulesCatalog::AvoidSuper
    ].freeze

    def self.all = @all ||= CATALOG.map { |checker| new(checker) }

    def self.named(name)
      all.find { |rule| rule.name == name } ||
        raise(Error, "sandi has no rule #{name}. It has #{all.map(&:name).join(", ")}")
    end

    def initialize(checker) = @checker = checker

    def name = @checker.rule_name
    def guidance = @checker.guidance
    def findings(source) = @checker.findings(source)
  end
end
