# frozen_string_literal: true

require "prism"

module Sandi
  module RulesCatalog
    # Practical Object-Oriented Design in Ruby, chapter 2: wrap instance variables in accessor methods instead of
    # referring to them directly. Reads are allowed in `initialize` and in the variable's own reader or predicate.
    class HideInstanceVariables < Prism::Visitor
      def self.rule_name = "HideInstanceVariables"

      def self.guidance
        "Wrap instance variables in accessor methods instead of reading them directly outside initialize or their own " \
          "reader method (e.g. add attr_reader and call the reader)."
      end

      def self.findings_in(sources) = sources.flat_map { |source| findings(source) }

      def self.findings(source)
        new(source.file).tap { |visitor| visitor.visit(source.root) }.findings
      end

      attr_reader :findings

      def initialize(file)
        super()
        @file, @scopes, @findings = file, [], []
      end

      def visit_def_node(node) = in_scope(node.name) { super }
      def visit_class_node(_node) = in_scope(nil) { super }
      def visit_module_node(_node) = in_scope(nil) { super }
      def visit_singleton_class_node(_node) = in_scope(nil) { super }

      def visit_call_node(node)
        return super unless node.block.is_a?(Prism::BlockNode) && scoped_block?(node)
        visit(node.receiver)
        visit(node.arguments)
        in_scope(defined_name(node)) { visit(node.block) }
      end

      def visit_instance_variable_read_node(node) = record(node)

      def visit_instance_variable_operator_write_node(node)
        record(node)
        super
      end

      def visit_instance_variable_or_write_node(node)
        record(node)
        super
      end

      def visit_instance_variable_and_write_node(node)
        record(node)
        super
      end

      private

      def in_scope(name)
        @scopes.push(name)
        yield
      ensure
        @scopes.pop
      end

      def record(node)
        return if allowed?(node.name)
        message = "reads #{node.name} directly instead of through an accessor method"
        @findings << Rule::Finding.new(@file, node.location.start_line, self.class.rule_name, message)
      end

      def allowed?(ivar)
        current = @scopes.last
        return false unless current
        current == :initialize || current.to_s.delete_suffix("?") == ivar.to_s.delete_prefix("@")
      end

      def scoped_block?(node)
        node.name == :define_method || (node.name == :new && %w[Class Module].include?(node.receiver&.slice))
      end

      def defined_name(node)
        return nil unless node.name == :define_method
        named = node.arguments&.arguments&.first
        named.unescaped.to_sym if named.is_a?(Prism::SymbolNode) || named.is_a?(Prism::StringNode)
      end
    end
  end
end
