# frozen_string_literal: true

require_relative "class_index"

module Sandi
  # The subclasses whose superclass is defined in the project's inspected files, each paired with its superclass source.
  class Subclasses
    Subclass = Data.define(:file, :line, :column, :code, :superclass) do
      def state = {"class" => code, "superclass" => superclass}
      def first_line = code[/.*/].strip
    end

    def self.in(sources) = new(sources).to_a

    def initialize(sources) = @index = ClassIndex.new(sources)

    def to_a = @index.entries.filter_map { |entry| place(entry) }

    private

    def place(entry)
      superclass = entry.node.superclass
      return unless superclass
      parent = @index.resolve(superclass.slice, namespace: entry.namespace)
      Subclass.new(entry.file, entry.node.location.start_line, entry.node.location.start_column, entry.code, parent) if parent
    end
  end
end
