// Keep the original code text intact for mdBook's copy button.
for (const block of document.querySelectorAll('.numbered-policy')) {
    const code = block.querySelector('pre > code');
    const lines = code.textContent.trimEnd().split('\n');
    const heredoc = block.classList.contains('heredoc');
    const numbers = lines.map((_, index) => {
        if (heredoc && (index === 0 || index === lines.length - 1)) return '';
        return heredoc ? index : index + 1;
    });
    code.dataset.lineNumbers = numbers.join('\n');
}
