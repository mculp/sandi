# frozen_string_literal: true

module Sandi
  # The classes in a file, each with its own de-indented source up to a class's worth of lines.
  class Classes
    Definition = Data.define(:file, :line, :column, :code) do
      def state = {"class" => code}
      def first_line = code[/.*/].strip
    end

    def self.in(sources) = sources.flat_map { |source| new(source).to_a }

    def initialize(source) = @source = source

    def to_a = class_nodes.map { |node| place(node) }

    private

    attr_reader :source

    def class_nodes = source.nodes.select { |node| node.type == :class_node }
    def place(node) = Definition.new(source.file, node.location.start_line, node.location.start_column, source.snippet(node))
  end
end
