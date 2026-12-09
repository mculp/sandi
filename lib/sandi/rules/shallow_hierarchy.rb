# frozen_string_literal: true

require "set"
require_relative "../class_index"

module Sandi
  module RulesCatalog
    # Practical Object-Oriented Design in Ruby, chapters 6 and 7: keep inheritance hierarchies shallow (at most one
    # project-defined superclass deep) and prefer composition over multi-level inheritance chains.
    class ShallowHierarchy
      MAX_DEPTH = 1

      def self.rule_name = "ShallowHierarchy"

      def self.guidance
        "Keep project inheritance hierarchies shallow (at most one level deep); use composition or modules instead of " \
          "subclassing a subclass."
      end

      def self.findings_in(sources) = new(sources).findings

      def initialize(sources) = @index = ClassIndex.new(sources)

      def findings = @index.entries.filter_map { |entry| finding(entry) }

      private

      def finding(entry)
        chain = ancestors(entry)
        return if chain.size <= MAX_DEPTH
        names = chain.map(&:full_name).join(" -> ")
        message = "inherits #{chain.size} levels deep in this project (#{names}); keep hierarchies shallow"
        Rule::Finding.new(entry.file, entry.node.location.start_line, self.class.rule_name, message)
      end

      def ancestors(entry)
        seen, chain, current = Set[entry], [], entry
        chain << current while (current = parent_of(current)) && seen.add?(current)
        chain
      end

      def parent_of(entry)
        return unless entry.node.superclass
        @index.lookup(entry.node.superclass.slice, namespace: entry.namespace)
      end
    end
  end
end
