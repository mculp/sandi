# frozen_string_literal: true

require "prism"
require_relative "../tests"

module Sandi
  module RulesCatalog
    # Practical Object-Oriented Design in Ruby, chapter 9, and "The Magic Tricks of Testing": do not test private
    # methods or internal state using `send`, `__send__`, `instance_variable_get` or `instance_variable_set`.
    class NoPrivateTestCalls
      IVAR_CALLS = %i[instance_variable_get instance_variable_set].freeze
      SEND_CALLS = %i[send __send__].freeze

      def self.rule_name = "NoPrivateTestCalls"

      def self.guidance
        "Do not call private methods (`send`/`__send__`) or inspect internal state (`instance_variable_get`/`set`) in " \
          "tests; test public incoming messages and outgoing commands instead."
      end

      def self.findings_in(sources, builder: method(:new))
        sources.select { |source| source.file.match?(Tests::TEST_FILE) }.flat_map { |source| builder.call(source).findings }
      end

      def initialize(source, finding_class: Rule::Finding)
        @source, @finding_class = source, finding_class
      end

      def findings
        source.nodes.select { |node| private_access?(node) }.map { |node| finding(node) }
      end

      private

      attr_reader :source, :finding_class

      def private_access?(node)
        return false unless node.type == :call_node
        IVAR_CALLS.include?(node.name) || literal_send?(node)
      end

      def literal_send?(node)
        return false unless SEND_CALLS.include?(node.name) && node.receiver
        first = node.arguments&.arguments&.first
        first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)
      end

      def finding(node)
        message = "calls #{node.name} in a test; test the public interface instead of private internals"
        finding_class.new(source.file, node.location.start_line, self.class.rule_name, message)
      end
    end
  end
end
