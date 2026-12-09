# Guidelines

sandi holds code to two kinds of advice from Sandi Metz.

**Rules** can be counted. A class is at most 100 lines, a method at most 5, a method takes at most 4 parameters, and
an entry point builds one object. RuboCop and Prism count them the same way every time.

**Guidelines** are the rest of what she says about code: responsibilities, dependencies, messages, names and comments.
Each comes down to a judgment no parser can make, so sandi asks Jev, a decision model that answers a typed question
about a piece of code with a probability. A guideline is one yes/no question about one place in the code, phrased so
that yes is the finding. A yes of 0.7 or more counts against the file in the same ratchet as the rules.

This page lists the guidelines sandi has, how they were calibrated, and the ones identified to build next.

## What makes a guideline work

Jev is built for fast, narrow judgments, the kind a reader makes in a second with the right code in front of them.

- **One judgment per question.** "Does this method do more than one thing?" works. "Is this method well designed?"
  doesn't. A question with "and" in it is two questions.
- **Yes is the finding.** A high answer is what counts against the file, so a question never asks whether code is
  free of something.
- **Criteria draw the line.** Jev reads a question literally. Each question's `true` and `false` criteria say where
  yes ends, with the boundary cases two reviewers would argue about.
- **Nothing a parser can count.** Lengths, counts and arithmetic belong in rules. Jev counts poorly, and RuboCop
  counts exactly.
- **A small state.** Jev's accuracy falls as its state fills with code the question isn't about. Sandi's rules help:
  a 5-line method and a 100-line class are small enough to send whole, so code that keeps the rules gets better
  judgments.
- **Calibrated before it counts.** A question's wording decides its answers. Before a guideline goes into
  `config/guidelines.yml`, ask it about labeled examples on each side of the line and about a real codebase, and
  check that 0.7 separates them. Made-up examples alone miss things: only sandi's own code showed that WhatComment's
  first wording counted doc comments too. Changing the wording later means every recorded answer to that question is
  asked again.

## The guidelines sandi has

Each guideline in `config/guidelines.yml` says what kinds of place it reads with `about:`: `comment` by default,
`trailing comment`, `method`, `class`, `subclass`, `module` or `test`, or a list of them. It is asked only about places
of those kinds. Every question about one place goes to Jev in one request, and places that read the same, such as one
method in two files, share it.

WhatComment and StaleComment are calibrated against Jev, as [Calibration](#calibration) describes. The method, class,
subclass, module and test guidelines aren't yet: they were written when no OpenRouter key was available to ask Jev
about examples, so treat their counts as a draft until they are.

### Comments

They read a comment written for people to read, not for tools, sent with the code it is about: the class, module or
def it documents, the method it sits in, or else the statement under it or around it, such as a constant, a `require`
or the class that a comment between its methods floats in. The state is `{"comment": ..., "code": ...}`.

**WhatComment**: *Is the comment a note inside a method that only says what the lines after it do?*
Practical Object-Oriented Design in Ruby (POODR), chapter 2. A comment that narrates a bit of code inside a method is a
method waiting to be extracted. Name the method for what the comment says, and the name can't drift from the code the
way a comment can. Comments that give a reason, a constraint or a decision are things code can't say, and they stay. A
comment above a class or method describes it rather than narrating it, so it doesn't count. It reads only comments on
lines of their own: its question is about the lines after a comment, and it was calibrated on those.

**StaleComment**: *Does the code contradict something the comment says about it?*
POODR, chapter 2. Comments aren't executed, so they decay as code changes around them, and a comment that disagrees
with the code misleads the readers who trust it. A claim about a method defined elsewhere doesn't count, since Jev
can't see that method. It also reads a comment after code on its line, sent with the method it is in or the statement
it follows, since where a comment sits doesn't change what the code can contradict.

### Methods

They read a method: each `def` and each `define_method` call given a block, which are the two that RuboCop's
`MethodLength` counts, wherever it is defined. It is sent with its own source from the start of the `def` or the call
to its closing `end` or brace, as though it began its line, so nothing else on its line goes with it. The state is
`{"method": ...}`. A method within Sandi's second rule is sent whole, and one over 100 lines is cut off there.

**AskForWhat**: *Does the method tell another object how to do a job step by step, rather than ask for what it wants?*
POODR, chapter 4, on asking for "what" instead of telling "how". A trip that tells a mechanic to clean the bicycle,
pump the tires and check the brakes knows the mechanic's job, and a trip that asks the mechanic to prepare the bicycle
doesn't. A parser can count the messages sent to one object. It can't tell a recipe from separate requests.

**Demeter**: *Does the method reach through an object to send a message to one of that object's collaborators?*
POODR, chapter 4, and 99 Bottles of OOP's programming aesthetic, which treats the urge to break the Law of Demeter as
a sign of a missing abstraction. `customer.bicycle.wheel.rotate` reaches through three objects.
`items.map(&:price).sum` transforms one value and is fine. Counting dots can't tell them apart.

**InjectDependency**: *Does the method create an object of a specific class that it could be given instead?*
POODR, chapter 3, on injecting dependencies and isolating instance creation, and 99 Bottles, on pushing object
creation to the edges. A parser finds `Wheel.new` in a method body. It can't tell a collaborator that should be
injected from a value the method rightly builds, such as a result or an error, or from a factory whose job is
building.

**TypeSwitch**: *Does the method decide what to do by checking what kind of object it has?*
POODR, chapter 5, on hidden ducks: `case` on a class, `kind_of?`, `is_a?` and `respond_to?` are each a duck type
waiting to be named. A parser finds those calls. It can't tell a duck in hiding from a boundary that turns outside
input into its own objects, or from a check on a library's objects that can't learn a new message.

**FlagParameter**: *Does a parameter of the method choose which of several behaviors it runs?*
"The Wrong Abstraction" (2016): a shared method that gains a parameter, and a conditional on it, for each caller that
differs. Her line is that "duplication is far cheaper than the wrong abstraction." A parser can find boolean
parameters, but not a mode passed as a symbol, a string or an options hash.

**NullCheck**: *Does the method branch on nil where an object that stands for nothing could take the message
instead?*
"Nothing is Something" (RailsConf 2015), on the null object. A parser counts `nil?` and `&.`. It can't tell a check on
real input from one that keeps passing a missing role around.

**HiddenStructure**: *Does the method read an array or hash by a position or key whose meaning has no name?*
POODR, chapter 2, on hiding data structures. A method that knows `cell[0]` is the rim and `cell[1]` the tire depends
on the structure of the data, and a Struct gives those positions names. `ARGV.first` is fine, and only a reader knows
the difference.

**OneJob**: *Does the method do more than one distinct job?*
POODR, chapter 2: methods, like classes, should have one responsibility. "All the Little Things" (RailsConf 2014)
adds the squint test, in which changes in a method's shape and color show where it does different kinds of work.
Five lines can still hold two jobs.

**ConceptName**: *Does the method's name say how it works or what concrete case it handles, rather than what it means?*
99 Bottles of OOP names a thing one level of abstraction above what it is now, such as `container` rather than
`bottle`. A name's meaning is all judgment.

**FeatureEnvy**: *Does the method use another object's data and methods far more than its own, so that it belongs on
that other object?*
"Get a Whiff of This" (RailsConf 2016) and POODR, chapter 4: a method that repeatedly queries a single collaborator to
compute a result about it belongs on that collaborator instead.

**CommandQueryMix**: *Does the method both perform a side effect or mutate state and compute and return a query value
callers depend on?*
POODR, chapters 4 and 9, and "The Magic Tricks of Testing" (RailsConf 2013): separate commands (which change state)
from queries (which answer a question without side effects).

### Classes

They read each `class` definition, sent de-indented up to 100 lines. The state is `{"class": ...}`.

**OneResponsibility**: *Does the class do more than one job, so that describing it in one sentence would take "and" or
"or"?*
POODR, chapter 2: describe the class in one sentence. "And" means more than one responsibility. "Or" means more than
one, and unrelated. Cohesion metrics count shared instance variables, which misses a class whose methods share state
but do unrelated jobs.

**EmbeddedType**: *Do the class's methods branch on an attribute that says what kind of thing the object is?*
POODR, chapter 6: an attribute like `style`, checked to choose between road and mountain behavior, is a subclass
waiting to be made.

**PrimitiveConcept**: *Does the class pass around a string or number that stands for a domain concept with behavior of
its own?*
99 Bottles of OOP, where the integer bottle number becomes an object once its behavior is spread across conditionals.
That's primitive obsession, a code smell.

**ExplicitInterface**: *Does the class leave internal helper methods public instead of marking them `private`?*
POODR, chapter 4: be explicit about public interfaces so callers can tell stable public messages from internal helpers.

**DataClump**: *Do multiple methods in the class repeatedly take or pass the same group of parameters together,
signaling a missing object?*
"Get a Whiff of This" (RailsConf 2016) and POODR, chapters 2–3: clusters like `(start_date, end_date)` or `(rim, tire)`
passing through multiple methods want to become a named object.

### Subclasses

They read each `class` with a superclass defined in the project's inspected files, sent with that superclass's source.
The state is `{"class": ..., "superclass": ...}`.

**SharingSubclass**: *Is the class a subclass only to reuse its superclass's code, rather than a more specific kind of
it?*
"Nothing is Something" and POODR, chapter 6: inheritance is for specialization, and composition is for sharing
behavior.

**LiskovViolation**: *Does the class break its superclass's contract by refusing an inherited message, changing
signatures incompatibly, or requiring callers to treat it differently?*
POODR, chapters 6 and 7: adhere to the Liskov Substitution Principle so every subclass can stand in for its superclass.

### Modules

They read each role `module` (one that directly defines behavior, skipping pure namespace wrappers), sent de-indented
up to 100 lines. The state is `{"module": ...}`.

**CohesiveRole**: *Is the module a grab-bag of unrelated helper methods rather than one cohesive role?*
POODR, chapter 7: modules share one clear role (such as `Schedulable`), not scattered utility functions.

**ModuleCoupling**: *Does the module rely on the including class's instance variables or internal details instead of
communicating through a narrow message contract?*
POODR, chapter 7: a role module should depend only on a small, documented message contract from its includer.

### Tests

They read each Minitest `def test_*` method and each RSpec or Minitest::Spec `it`/`specify` block in a test or spec
file whose class under test is defined in the project's inspected files, sent with that class. The state is
`{"test": ..., "code": ...}`.

**TestsHow**: *Does the test check how the object does its work, such as a private method or an outgoing query, rather
than what it returns or the commands it sends?*
POODR, chapter 9: test an incoming message by its result or its public side effects, expect an outgoing command, and
leave private methods and outgoing queries alone.

**MocksSubject**: *Does the test stub or mock methods on the object under test itself rather than on collaborators at
its boundary?*
POODR, chapter 9, and "The Magic Tricks of Testing" (RailsConf 2013): inject doubles for collaborators, never stub
methods on the subject under test.

## Calibration

The comment questions were calibrated on November 4, 2026, against `typesafe/jev-1.14`. OpenRouter answered it with the
snapshot `typesafe/jev-1.14-20261014`, the same one `jev-latest` pointed to. Each question was asked three times about
49 labeled examples: comments inside methods that narrate or explain, comments above definitions, and the same code
under a comment that is true of it and one the code contradicts. They were also asked about sandi's own comments.

| | Caught | Missed | Correct no | False yes | Lowest labeled yes | Highest labeled no |
| --- | --- | --- | --- | --- | --- | --- |
| WhatComment | 9 | 0 | 39 | 0 | 0.82 | 0.38 |
| StaleComment | 11 | 2 | 36 | 0 | 0.37 | 0.47 |

What the calibration showed:

- **WhatComment's first wording counted doc comments too.** Its criteria included naming what a method already does,
  and 13 of the 52 comments in sandi's code and tests came back yes, every one of them above a `def` or `class`.
  POODR's advice is about a comment inside a method, so the question now asks about those, and no comment above a
  definition, made up or in sandi, reached 0.6.
- **StaleComment misses what takes more than a glance.** A retry limit that only counting through a recursion can
  check scored 0.37, and a wrong method name that reads as a description, "Calls normalize" above a call to
  `sanitize!`, scored 0.54. Jev counts poorly, as above.
- **StaleComment also counts a comment a reader could misread.** In `lib/sandi/ratchet.rb`, "0 when no count rose
  above the baseline, 1 when one did" sat above a method that prints and returns, and it scored 0.67 to 0.79. Turning
  guidelines on for sandi's own code recorded it at 0.68 in one run and 0.77 in the next, which failed that run. The
  comment now begins "The exit status:", which says what the numbers are, and it scores 0.15.
- **Jev is steady but not fixed.** Asked the same question again, its answer usually moved by a hundredth or two, and
  by 0.22 at most, so a borderline answer can land on either side of 0.7. Recording each answer is what keeps a count
  from moving on its own, and the answer recorded first is the one that counts. A comment that scores near 0.7 is
  reworded, not asked about again until it passes.

The questions were later asked about two more kinds of place: comments above a constant or another statement, and
comments after code. On November 7, 2026, a smaller check put 28 labeled examples to the same Jev, each three times:
comments that the code contradicts, such as by a wrong number or a wrong name, and comments it agrees with. The
comments after code went to StaleComment alone, and the ones above a statement to both questions.

| | Caught | Missed | Correct no | False yes | Lowest labeled yes | Highest labeled no |
| --- | --- | --- | --- | --- | --- | --- |
| StaleComment, after code | 6 | 0 | 6 | 0 | 0.73 | 0.17 |
| StaleComment, above a statement | 5 | 1 | 10 | 0 | 0.19 | 0.31 |
| WhatComment, above a statement | 0 | 0 | 16 | 0 | none | 0.11 |

- **0.7 still separates them for StaleComment.** It caught every stale comment after code, and the accurate ones stayed
  under 0.2. Above a statement it missed one: "Matches a shebang line." over a regexp for a `rubocop:` directive, at
  0.20, a claim that takes reading the pattern, which is the kind of miss described above.
- **WhatComment said no to every comment above a statement,** as its question asks, including "Set the limit to ten."
  over `LIMIT = 10`, which narrates the line under it (0.06).
- **The examples were written to be clear-cut,** so this checks that the line holds, not how often Jev is right.

sandi runs both guidelines on its own comments, from the answers committed in `.sandi-judgments.json`: 328 questions
about the 164 comments in its Ruby files, which are the library, the executable, the tests and the project's own files.
Asking 86 of them in one run took 2.1 seconds and about a tenth of a cent. None counts, and the highest is 0.69,
WhatComment on the comment above `AutocorrectGuidelinesTest` in `test/autocorrect_guidelines_test.rb`. CI replays the
answers and needs no key, so a comment that changes shows as not judged until someone records its answers with
`sandi --update`.

## Advice that is a rule after all

Some of her advice can be counted exactly with Prism, so sandi ships them as opt-in rules under `rules:` in
`.sandi.yml` rather than Jev questions:

- **HideInstanceVariables** (POODR, chapter 2): an instance variable read outside `initialize` or its own reader or
  predicate (`def foo`, `def foo?`, `define_method(:foo)`).
- **ArgumentOrder** (POODR, chapter 3): a method taking more than one positional parameter (excluding `[]=`), where
  keyword arguments would remove argument-order dependencies.
- **ExplicitDefaults** (POODR, chapter 3): using `hash[:key] || default` (or string key) instead of `Hash#fetch` or
  keyword defaults, which silently overrides intentional `false` or `nil` values.
- **AvoidSuper** (POODR, chapter 6): a call to `super`, where a hook message from the superclass would decouple the
  subclass from the superclass's algorithm.
- **ShallowHierarchy** (POODR, chapters 6–7): a class whose project-defined superclass chain is deeper than one level
  (a subclass of a subclass), signaling a hierarchy to flatten or replace with composition.
- **NoPrivateTestCalls** (POODR, chapter 9 & "The Magic Tricks of Testing"): calling `send`/`__send__` with a literal
  method name or `instance_variable_get`/`instance_variable_set` in test or spec files.

## What to build next

1. Calibrate the method, class, subclass, module and test guidelines against Jev on labeled examples and real codebases
   once an OpenRouter key is available, and turn calibrated ones on for sandi.
2. Add any further rules from POODR and 99 Bottles that Prism can count cleanly without false positives.
