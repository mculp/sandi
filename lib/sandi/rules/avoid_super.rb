# frozen_string_literal: true

module Sandi
  module RulesCatalog
    # Practical Object-Oriented Design in Ruby, chapter 6: decouple subclasses from their superclass by letting the
    # superclass send hook messages rather than requiring subclasses to call `super`.
    class AvoidSuper
      SUPER_NODES = %i[super_node forwarding_super_node].freeze
      MESSAGE = "calls super; let the superclass send a hook message instead"

      def self.rule_name = "AvoidSuper"

      def self.guidance
        "Avoid calling super in subclasses; let the superclass call a hook method instead so subclasses do not know " \
          "its algorithm."
      end

      def self.findings_in(sources) = sources.flat_map { |source| findings(source) }
      def self.findings(source) = new(source).findings

      def initialize(source) = @source = source

      def findings
        @source.nodes.select { |node| SUPER_NODES.include?(node.type) }.map { |node| finding(node) }
      end

      private

      def finding(node)
        Rule::Finding.new(@source.file, node.location.start_line, self.class.rule_name, MESSAGE)
      end
    end
  end
end
