# frozen_string_literal: true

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

      def self.findings_in(sources, builder: method(:new)) = builder.call(sources).findings

      def initialize(sources, index: ClassIndex.new(sources), finding_class: Rule::Finding)
        @index, @finding_class = index, finding_class
      end

      def findings = index.entries.filter_map { |entry| finding(entry) }

      private

      attr_reader :index, :finding_class

      def finding(entry)
        chain = ancestors(entry)
        return if chain.size <= MAX_DEPTH
        names = chain.map(&:full_name).join(" -> ")
        message = "inherits #{chain.size} levels deep in this project (#{names}); keep hierarchies shallow"
        finding_class.new(entry.file, entry.line, self.class.rule_name, message)
      end

      def ancestors(entry)
        seen, chain, current = {entry => true}, [], entry
        chain << current while (current = parent_of(current)) && !seen[current] && (seen[current] = true)
        chain
      end

      def parent_of(entry)
        return unless entry.superclass_name
        index.lookup(entry.superclass_name, namespace: entry.namespace)
      end
    end
  end
end
