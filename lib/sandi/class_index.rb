# frozen_string_literal: true

require "prism"

module Sandi
  # Index of class definitions across parsed files, tracking enclosing namespaces so superclasses and classes under test
  # can be resolved to their source snippets.
  class ClassIndex
    Entry = Data.define(:file, :line, :column, :superclass_name, :full_name, :short_name, :namespace, :code)

    # Walks one file's AST and collects every class definition with its enclosing namespace.
    class Collector < Prism::Visitor
      def self.collect(source)
        visitor = new(source)
        visitor.visit(source.root)
        visitor.entries
      end

      attr_reader :entries

      def initialize(source, entry_class: Entry)
        @source, @entry_class, @namespace, @entries = source, entry_class, [], []
      end

      def visit_module_node(node) = nested(node.constant_path.slice) { visit_child_nodes(node) }

      def visit_class_node(node)
        entries << build_entry(node)
        nested(node.constant_path.slice) { visit_child_nodes(node) }
      end

      private

      attr_reader :source, :entry_class, :namespace

      def build_entry(node)
        full = (namespace + [node.constant_path.slice]).join("::").delete_prefix("::")
        loc = node.location
        entry_class.new(source.file, loc.start_line, loc.start_column, node.superclass&.slice,
                        full, full.split("::").last, namespace.dup, source.snippet(node))
      end

      def nested(name)
        namespace.push(name)
        yield
      ensure
        namespace.pop
      end
    end

    def initialize(sources, collector: Collector)
      @entries = sources.flat_map { |source| collector.collect(source) }
    end

    attr_reader :entries

    def lookup(name, namespace: [], prefer_outside: nil)
      return nil if name.to_s.empty?
      exact_match(name: name, namespace: namespace, prefer_outside: prefer_outside) ||
        short_match(name: name, prefer_outside: prefer_outside)
    end

    def resolve(name, namespace: [], prefer_outside: nil)
      lookup(name, namespace: namespace, prefer_outside: prefer_outside)&.code
    end

    private

    def exact_match(name:, namespace:, prefer_outside:)
      candidates(name: name, namespace: namespace).filter_map do |target|
        pick(matches: entries.select { |entry| entry.full_name == target }, excluded_file: prefer_outside)
      end.first
    end

    def candidates(name:, namespace:)
      return [name.delete_prefix("::")] if name.start_with?("::")
      namespace.size.downto(0).map { |depth| [*namespace.first(depth), name].join("::") }
    end

    def short_match(name:, prefer_outside:)
      short = name.split("::").last
      pick(matches: entries.select { |entry| entry.short_name == short }, excluded_file: prefer_outside)
    end

    def pick(matches:, excluded_file:)
      matches.min_by { |entry| entry.file == excluded_file ? 1 : 0 }
    end
  end
end
