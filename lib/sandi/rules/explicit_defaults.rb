# frozen_string_literal: true

require "prism"

module Sandi
  module RulesCatalog
    # Practical Object-Oriented Design in Ruby, chapter 3: explicitly define defaults with `fetch` or keyword defaults
    # rather than `args[:key] || default`, which silently overrides intentional `false` or `nil` values.
    class ExplicitDefaults
      MESSAGE = "uses `||` on a hash lookup for a default; use `fetch` or keyword argument defaults instead"

      def self.rule_name = "ExplicitDefaults"

      def self.guidance
        "Use Hash#fetch or keyword argument defaults instead of `hash[:key] || default`, which overrides false or nil."
      end

      def self.findings_in(sources, builder: method(:new)) = sources.flat_map { |source| builder.call(source).findings }

      def initialize(source, finding_class: Rule::Finding)
        @source, @finding_class = source, finding_class
      end

      def findings
        source.nodes.select { |node| fallback_default?(node) }.map { |node| finding(node) }
      end

      private

      attr_reader :source, :finding_class

      def fallback_default?(node)
        node.type == :or_node && hash_lookup?(node.left)
      end

      def hash_lookup?(node)
        return false unless node.type == :call_node && node.name == :[]
        args = node.arguments&.arguments
        args&.size == 1 && (args.first.is_a?(Prism::SymbolNode) || args.first.is_a?(Prism::StringNode))
      end

      def finding(node)
        finding_class.new(source.file, node.location.start_line, self.class.rule_name, MESSAGE)
      end
    end
  end
end
