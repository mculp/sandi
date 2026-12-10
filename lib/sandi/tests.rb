# frozen_string_literal: true

require "prism"
require_relative "class_index"

module Sandi
  # The test cases in test or spec files whose class under test is defined in the project's inspected files.
  class Tests
    TEST_FILE = /(?:(?:\A|\/)(?:test|spec)\/|_(?:test|spec)\.rb\z)/
    SPEC_EXAMPLES = %i[it specify].freeze

    TestCase = Data.define(:file, :line, :column, :code, :subject) do
      def state = {"test" => code, "code" => subject}
      def first_line = code[/.*/].strip
    end

    # Walks one test file and collects Minitest `def test_*` methods and RSpec/Minitest::Spec `it`/`specify` blocks.
    class Scanner < Prism::Visitor
      def self.scan(source:, index:)
        visitor = new(source: source, index: index)
        visitor.visit(source.root)
        visitor.cases
      end

      attr_reader :cases

      def initialize(source:, index:, case_class: TestCase)
        @source, @index, @case_class, @subjects, @cases = source, index, case_class, [], []
      end

      def visit_class_node(node) = with_subject(subject_from_class(node.constant_path.slice)) { visit_child_nodes(node) }
      def visit_def_node(node) = (record(node) if node.name.to_s.start_with?("test_"))

      def visit_call_node(node)
        return visit_describe(node) if describe_block?(node)
        example_block?(node) ? record(node) : visit_child_nodes(node)
      end

      private

      attr_reader :source, :index, :case_class, :subjects

      def example_block?(node) = node.block.is_a?(Prism::BlockNode) && SPEC_EXAMPLES.include?(node.name)
      def visit_describe(node) = with_subject(subject_from_describe(node)) { visit_child_nodes(node) }
      def describe_block?(node) = node.block.is_a?(Prism::BlockNode) && describe?(node)

      def record(node)
        subject = resolved_subject
        cases << build_case(node: node, subject: subject) if subject
      end

      def build_case(node:, subject:)
        case_class.new(source.file, node.location.start_line, node.location.start_column, source.snippet(node), subject)
      end

      def resolved_subject
        hints = [*subjects.reverse.compact, subject_from_file]
        hints.filter_map { |hint| index.resolve(hint, prefer_outside: source.file) }.first
      end

      def with_subject(hint)
        subjects.push(hint)
        yield
      ensure
        subjects.pop
      end

      def describe?(node) = node.name == :describe && (node.receiver.nil? || node.receiver.slice == "RSpec")

      def subject_from_class(name)
        parts = name.split("::")
        stripped = parts.last.sub(/\ATest(?=[A-Z])/, "").sub(/Test\z/, "")
        [*parts[0...-1], stripped].join("::") unless stripped == parts.last || stripped.empty?
      end

      def subject_from_describe(node)
        arg = node.arguments&.arguments&.first
        arg.slice if arg.is_a?(Prism::ConstantReadNode) || arg.is_a?(Prism::ConstantPathNode)
      end

      def subject_from_file
        stem = File.basename(source.file, ".rb").sub(/_(?:test|spec)\z/, "")
        stem.split("_").map(&:capitalize).join
      end
    end

    def self.in(sources) = new(sources).to_a

    def initialize(sources, index: ClassIndex.new(sources), scanner: Scanner)
      @sources, @index, @scanner = sources, index, scanner
    end

    def to_a
      sources.select { |source| source.file.match?(TEST_FILE) }.flat_map { |source| scanner.scan(source: source, index: index) }
    end

    private

    attr_reader :sources, :index, :scanner
  end
end
