// Typst header for DOCUMENTATION.pdf, included by pandoc (-H).
// A4, page numbers.  Level-1 headings (chapters) and level-2
// headings (one reference entry each) start a new page, so every
// function gets its own page in the manual.
#set page(paper: "a4", margin: 1.8cm, numbering: "1", number-align: center)
#set text(size: 9.5pt)
#set par(justify: true, leading: 0.55em, spacing: 0.7em)
#show heading.where(level: 1): it => { pagebreak(weak: true); text(size: 16pt, it) }
#show heading.where(level: 2): it => { pagebreak(weak: true); text(size: 12.5pt, it) }
#show raw: set text(size: 8.5pt)
