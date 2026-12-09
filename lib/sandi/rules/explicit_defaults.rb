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

      def self.findings_in(sources) = sources.flat_map { |source| new(source).findings }

      def initialize(source) = @source = source

      def findings
        @source.nodes.select { |node| hash_or_default?(node) }.map { |node| finding(node) }
      end

      private

      def hash_or_default?(node)
        node.type == :or_node && hash_lookup?(node.left)
      end

      def hash_lookup?(node)
        return false unless node.type == :call_node && node.name == :[]
        args = node.arguments&.arguments
        args&.size == 1 && (args.first.is_a?(Prism::SymbolNode) || args.first.is_a?(Prism::StringNode))
      end

      def finding(node)
        Rule::Finding.new(@source.file, node.location.start_line, self.class.rule_name, MESSAGE)
      end
    end
  end
end
