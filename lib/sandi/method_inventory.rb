# frozen_string_literal: true

require "prism"
require_relative "source"

module Sandi
  # Counts defined methods (def and define_method blocks) in Ruby source so autocorrect never keeps a rewrite that
  # deleted a method.
  class MethodInventory
    def initialize(source_class: Source) = @source_class = source_class

    def lost(original:, rewrite:)
      now = defined_in(rewrite)
      gone = defined_in(original).select { |name, count| now.fetch(name, 0) < count }.keys
      "it no longer defines #{gone.join(", ")}" unless gone.empty?
    end

    private

    attr_reader :source_class

    def defined_in(source) = build_source(source).method_nodes.map { |node| name_of(node) }.tally
    def build_source(source) = source_class.new(file: "", parse: Prism.parse(source))

    def name_of(node)
      return node.name if node.type == :def_node
      named = node.arguments&.arguments&.first
      return named.unescaped.to_sym if named.is_a?(Prism::SymbolNode) || named.is_a?(Prism::StringNode)
      :"define_method(#{node.arguments&.slice})"
    end
  end
end
