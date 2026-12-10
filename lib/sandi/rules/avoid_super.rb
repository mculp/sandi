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

      def self.findings_in(sources, builder: method(:new)) = sources.flat_map { |source| builder.call(source).findings }
      def self.findings(source, builder: method(:new)) = builder.call(source).findings

      def initialize(source, finding_class: Rule::Finding)
        @source, @finding_class = source, finding_class
      end

      def findings
        source.nodes.select { |node| SUPER_NODES.include?(node.type) }.map { |node| finding(node) }
      end

      private

      attr_reader :source, :finding_class

      def finding(node)
        finding_class.new(source.file, node.location.start_line, self.class.rule_name, MESSAGE)
      end
    end
  end
end
