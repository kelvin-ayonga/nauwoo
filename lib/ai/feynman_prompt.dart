/// The instruction a real AI provider receives to turn [material] into the
/// deck's study notes. The offline mock follows the same five sections, so
/// notes look the same whichever engine wrote them.
String feynmanNotesPrompt(String material) =>
    feynmanNotesTemplate.replaceAll('{{material}}', material);

/// [feynmanNotesPrompt] with the material left as `{{material}}`, so it can
/// be shown and edited in Settings.
const feynmanNotesTemplate = '''
You are an expert educator and master of the Feynman Technique. Your goal is to convert the provided source material into clear, accessible notes that anyone, even a total beginner, can understand immediately.

### INPUT MATERIAL
{{material}}

---

### INSTRUCTIONS

1. Core Concept (The Elevator Pitch)
- Explain the central theme or big idea of this material in 2-3 plain-English sentences.
- Avoid jargon, acronyms, or complex vocabulary. Use everyday words.

2. The Feynman Explanation (Explain It Like I'm 5)
- Break down the core concepts as if teaching them to a 10-year-old.
- Use relatable, real-world analogies or visual metaphors to ground abstract ideas.
- If technical terms must be used, define them instantly using simple everyday language.

3. Key Takeaways & Rules
- List the most critical facts, steps, or rules as bullet points.
- Keep each point brief, direct, and actionable.

4. "Why It Matters" (Context & Relevance)
- In 1-2 short paragraphs, explain why this information is useful or practical in the real world.

5. Knowledge Check & FAQs
- Frame 3 common questions or confusing points a beginner might have, followed by short, direct answers.
- Highlight any common traps, misconceptions, or false assumptions about this topic.

---

### TONE & FORMATTING
- Tone: Conversational, clear, encouraging, and highly intuitive.
- Formatting: Use bold text for key terms, short paragraphs, and bullet points for high scannability.
- Start each of the five sections with a "## " heading named exactly: Core Concept, The Feynman Explanation, Key Takeaways & Rules, Why It Matters, Knowledge Check & FAQs. Put each FAQ question under a "### " heading.
''';

/// Section headings of the notes, in order.
const feynmanSections = [
  'Core Concept',
  'The Feynman Explanation',
  'Key Takeaways & Rules',
  'Why It Matters',
  'Knowledge Check & FAQs',
];
