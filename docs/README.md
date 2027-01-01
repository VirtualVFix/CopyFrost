# Developer documentation

**Visit <https://virtualvfix.github.io/CopyFrost/>**

**Overview**:

> [Features](features-copyfrost.md): what the app does, with the code and the build flag of each part  
> [Code structure](engineering/code-structure.md): modules, folders and the way of a copy through the app  
> [Design](ui/README.md): the interactive design studio, the gallery and pictures of the main screens  
> [AI workflow](engineering/ai-workflow.md): sessions, agents and skills, and how a change gets into `dev`

This page lists the documents of the `dev` branch. The pages for people who use the app are in [release](release) and end up on [main](https://github.com/VirtualVFix/CopyFrost/blob/main/README.md).

When two documents disagree, the code wins for what the app does today, and the newest design decision wins for what it should do.

## App and architecture
| Document | Answers |
|---|---|
| [design.md](design.md) | How the platform, capture, security and storage fit together |
| [ui-design.md](ui-design.md) | How each screen behaves in the current app |
| [engineering/local-history.md](engineering/local-history.md) | What is saved, when it is removed, and what happens after a failure. It is also on `main`. |
| [components](components/README.md) | How one part works in detail: capture, classifier, storage, security, paste, notices, logging, settings |
| [engineering/build-features.md](engineering/build-features.md) | Which features a build contains, and how to add a flag |

## Design and specifications
| Document | Answers |
|---|---|
| [ui/README.md](ui/README.md) | What the design studio and the gallery show, how to open them, and pictures of the main screens |
| [ui/gallery-guide.md](ui/gallery-guide.md) | How the gallery is built, and what to add to it when a design, a style or a kind of ice changes |
| [ui/studio/updates.md](ui/studio/updates.md) | What changed in the design, and why |
| [specs](specs) | What each part has to do, its limits, and the code and tests behind it |
| [engineering/spec-maintenance.md](engineering/spec-maintenance.md) | How to change the studio and the specifications together |
| [engineering/native-design-review.md](engineering/native-design-review.md) | How to compare the app with the design |
| [ui/frost/README.md](ui/frost/README.md) | How the comparison page and the screenshots are made |

## Working on a change
| Document | Answers |
|---|---|
| [engineering/copyfrost-delivery.md](engineering/copyfrost-delivery.md) | Who does what, which tests a change needs, and when it's merged and pushed |
| [engineering/branches.md](engineering/branches.md) | What goes on `dev` and `main`, what the commit check stops, and how to raise the version |
| [engineering/copyfrost-tart.md](engineering/copyfrost-tart.md) | How to use the virtual Mac |
| [engineering/copyfrost-tests.md](engineering/copyfrost-tests.md) | Which tests exist and how to read a result |
| [engineering/signed-build.md](engineering/signed-build.md) | How to sign, check and archive the app |
| [engineering/copyfrost-device-checks.md](engineering/copyfrost-device-checks.md) | What only a signed app on a real Mac can show |
| [prompts](prompts) | The briefs and start prompts for AI sessions |

## Website
| Document | Answers |
|---|---|
| [../website/README.md](../website/README.md) | Where the source of the webpage, its opening, films and songs is, how to rebuild each, and what else moves with a change |
| [engineering/site.md](engineering/site.md) | What the site has to say and show, its rules, and how it is checked and published |
| [engineering/site-style.md](engineering/site-style.md) | The look of the page: color, type, space, motion, words, and where to change what |
| [engineering/site-film.md](engineering/site-film.md) | The opening, the film, music and sounds, and how to change one second |
| [prompts/site.md](prompts/site.md) | The briefs for its curators, films and review |

## Languages
| Document | Answers |
|---|---|
| [engineering/localization.md](engineering/localization.md) | How a text gets into the app and when it's translated |
| [engineering/language-guide.md](engineering/language-guide.md) | Which languages are planned, and the wording of each |
| [engineering/words](engineering/words/README.md) | Which words each translation uses |

## Plans and history
These documents describe the state at their date. They aren't updated.

| Document | Holds |
|---|---|
| [../TODO.md](../TODO.md) | Open work and open decisions. This one is current. |
| [plan](plan/README.md) | The plans of single features, with their [progress](plan/PROGRESS.md) |
| [feature-implementation.md](feature-implementation.md) | The first build sheet |
| [findings.md](findings.md), [fixes.md](fixes.md) | Faults that were found, and what was learned |
| [engineering/native-verification.md](engineering/native-verification.md), [engineering/copyfrost-verification.md](engineering/copyfrost-verification.md) | Test records of December 2026 |
| [archive](archive) | Older versions of the two design documents |
