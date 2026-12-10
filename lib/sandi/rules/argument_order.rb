# frozen_string_literal: true

require "prism"

module Sandi
  module RulesCatalog
    # Practical Object-Oriented Design in Ruby, chapter 3: remove argument-order dependencies by using keyword arguments
    # whenever a method takes more than one positional parameter.
    class ArgumentOrder
      # Counts the fixed positional slots of a Prism ParametersNode.
      class Signature
        def initialize(params) = @params = params

        def positional_count
          return 0 unless params
          params.requireds.size + params.optionals.size + params.posts.size
        end

        private

        attr_reader :params
      end

      def self.rule_name = "ArgumentOrder"

      def self.guidance
        "A method takes at most one positional parameter; convert multi-parameter positional lists to keyword arguments " \
          "so callers do not depend on argument order."
      end

      def self.findings_in(sources, builder: method(:new)) = sources.flat_map { |source| builder.call(source).findings }
      def self.findings(source, builder: method(:new)) = builder.call(source).findings

      def initialize(source, finding_class: Rule::Finding)
        @source, @finding_class = source, finding_class
      end

      def findings = source.method_nodes.filter_map { |node| finding(node) }

      private

      attr_reader :source, :finding_class

      def finding(node)
        return if method_name(node) == :[]=
        count = build_signature(parameters(node)).positional_count
        return if count <= 1
        message = "takes #{count} positional parameters; use keyword arguments to remove argument-order dependencies"
        finding_class.new(source.file, node.location.start_line, self.class.rule_name, message)
      end

      def build_signature(params) = Signature.new(params)

      def method_name(node)
        return node.name if node.type == :def_node
        named = node.arguments&.arguments&.first
        named.unescaped.to_sym if named.is_a?(Prism::SymbolNode) || named.is_a?(Prism::StringNode)
      end

      def parameters(node)
        return node.parameters if node.type == :def_node
        block_parameters(node.block)
      end

      def block_parameters(block)
        params = block.parameters
        params.parameters if params.is_a?(Prism::BlockParametersNode)
      end
    end
  end
end
