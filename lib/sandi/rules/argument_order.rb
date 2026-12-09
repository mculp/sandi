# frozen_string_literal: true

require "prism"

module Sandi
  module RulesCatalog
    # Practical Object-Oriented Design in Ruby, chapter 3: remove argument-order dependencies by using keyword arguments
    # whenever a method takes more than one positional parameter.
    class ArgumentOrder
      def self.rule_name = "ArgumentOrder"

      def self.guidance
        "A method takes at most one positional parameter; convert multi-parameter positional lists to keyword arguments " \
          "so callers do not depend on argument order."
      end

      def self.findings_in(sources) = sources.flat_map { |source| findings(source) }
      def self.findings(source) = new(source).findings

      def initialize(source) = @source = source

      def findings = @source.method_nodes.filter_map { |node| finding(node) }

      private

      def finding(node)
        return if method_name(node) == :[]=
        count = positional_count(parameters(node))
        return if count <= 1
        message = "takes #{count} positional parameters; use keyword arguments to remove argument-order dependencies"
        Rule::Finding.new(@source.file, node.location.start_line, self.class.rule_name, message)
      end

      def method_name(node)
        return node.name if node.type == :def_node
        named = node.arguments&.arguments&.first
        named.unescaped.to_sym if named.is_a?(Prism::SymbolNode) || named.is_a?(Prism::StringNode)
      end

      def parameters(node)
        return node.parameters if node.type == :def_node
        block_params = node.block.parameters
        block_params.parameters if block_params.is_a?(Prism::BlockParametersNode)
      end

      def positional_count(params)
        return 0 unless params
        params.requireds.size + params.optionals.size + params.posts.size
      end
    end
  end
end
