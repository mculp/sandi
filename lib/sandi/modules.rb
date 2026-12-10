# frozen_string_literal: true

module Sandi
  # The role modules in a file: each module that defines behavior directly (methods, accessors, mixins or class
  # methods), skipping pure namespace wrappers that only group classes, modules or constants.
  class Modules
    BEHAVIOR_NODES = %i[def_node singleton_class_node].freeze
    BEHAVIOR_CALLS = %i[
      define_method attr_reader attr_writer attr_accessor include prepend extend
      module_function alias_method private protected public
    ].freeze

    Definition = Data.define(:file, :line, :column, :code) do
      def state = {"module" => code}
      def first_line = code[/.*/].strip
    end

    def self.in(sources) = sources.flat_map { |source| new(source).to_a }

    def initialize(source) = @source = source

    def to_a = role_modules.map { |node| place(node) }

    private

    attr_reader :source

    def role_modules = source.nodes.select { |node| node.type == :module_node && defines_behavior?(node) }

    def defines_behavior?(node)
      statements = node.body.is_a?(Prism::StatementsNode) ? node.body.body : []
      statements.any? { |stmt| behavior?(stmt) }
    end

    def behavior?(stmt)
      BEHAVIOR_NODES.include?(stmt.type) || (stmt.type == :call_node && BEHAVIOR_CALLS.include?(stmt.name))
    end

    def place(node) = Definition.new(source.file, node.location.start_line, node.location.start_column, source.snippet(node))
  end
end
