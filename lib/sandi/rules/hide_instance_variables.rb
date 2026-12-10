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

      def self.findings(source, builder: method(:new))
        visitor = builder.call(source.file)
        visitor.visit(source.root)
        visitor.findings
      end

      attr_reader :findings

      def initialize(file, finding_class: Rule::Finding)
        @file, @finding_class, @scopes, @findings = file, finding_class, [], []
      end

      def visit_def_node(node) = in_scope(node.name) { visit_child_nodes(node) }
      def visit_class_node(node) = in_scope(nil) { visit_child_nodes(node) }
      def visit_module_node(node) = in_scope(nil) { visit_child_nodes(node) }
      def visit_singleton_class_node(node) = in_scope(nil) { visit_child_nodes(node) }

      def visit_call_node(node)
        return visit_child_nodes(node) unless node.block.is_a?(Prism::BlockNode) && scoped_block?(node)
        visit(node.receiver)
        visit(node.arguments)
        in_scope(defined_name(node)) { visit(node.block) }
      end

      def visit_instance_variable_read_node(node) = record(node)
      def visit_instance_variable_operator_write_node(node) = visit_compound_write(node)
      def visit_instance_variable_or_write_node(node) = visit_compound_write(node)
      def visit_instance_variable_and_write_node(node) = visit_compound_write(node)

      private

      attr_reader :file, :finding_class, :scopes

      def visit_compound_write(node)
        record(node)
        visit_child_nodes(node)
      end

      def in_scope(name)
        scopes.push(name)
        yield
      ensure
        scopes.pop
      end

      def record(node) = (findings << build_finding(node) unless allowed?(node.name))

      def build_finding(node)
        message = "reads #{node.name} directly instead of through an accessor method"
        finding_class.new(file, node.location.start_line, self.class.rule_name, message)
      end

      def allowed?(ivar)
        current = scopes.last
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
