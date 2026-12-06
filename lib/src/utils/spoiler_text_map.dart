import 'package:flutter/rendering.dart';

import 'text_layout_client.dart';

/// Ordered view of every text-bearing render object in a subtree, exposing
/// a single concatenated document space for range resolution.
///
/// Fragments are collected in tree order: `RenderEditable` and
/// `RenderParagraph` interleave exactly as they appear in the render tree,
/// so an offset N in the document space means "the Nth code unit of text,
/// walking the subtree top to bottom" — replacing the previous dual-space
/// convention where `textRanges` indexed the editable-concatenation and the
/// paragraph-concatenation simultaneously.
///
/// `editableMasks` addressing is unchanged: entry `i` pairs with
/// [editableSources]`[i]` (editables only) in that editable's local offsets.
class SpoilerTextMap {
  SpoilerTextMap._(this.sources, this.editableSources, this.viewportOffsets);

  /// A [SpoilerTextMap] containing no text fragments.
  SpoilerTextMap.empty() : this._(const [], const [], const {});

  /// Builds the map by walking [root]'s subtree once in tree order.
  factory SpoilerTextMap.fromSubtree(RenderObject root) {
    final sources = <(TextLayoutClient, TextRange)>[];
    final editableSources = <RenderEditableLayoutClient>[];
    final offsets = <ViewportOffset>{};
    var documentEnd = 0;

    void visit(RenderObject node) {
      if (node is RenderEditable) {
        final source = RenderEditableLayoutClient(node);
        final length = source.text.length;
        sources.add((
          source,
          TextRange(start: documentEnd, end: documentEnd + length),
        ));
        documentEnd += length;
        editableSources.add(source);
        offsets.add(node.offset);
      } else if (node is RenderParagraph) {
        final source = RenderParagraphLayoutClient(node);
        final length = source.text.length;
        sources.add((
          source,
          TextRange(start: documentEnd, end: documentEnd + length),
        ));
        documentEnd += length;
      }

      // Any scrollable inside the subtree moves fragments without a
      // layout pass — its offset must invalidate the rect cache.
      if (node is RenderViewportBase) {
        offsets.add(node.offset);
      } else if (node is RenderAbstractViewport) {
        // _RenderSingleChildViewport (SingleChildScrollView) is a private
        // class implementing RenderAbstractViewport; its `offset` getter
        // is public, so reach it dynamically.
        try {
          final dynamic viewport = node;
          final offset = viewport.offset;
          if (offset is ViewportOffset) offsets.add(offset);
        } catch (_) {
          // Viewport without an accessible offset — skipped.
        }
      }
      node.visitChildren(visit);
    }

    visit(root);
    return SpoilerTextMap._(sources, editableSources, offsets);
  }

  /// (source, documentRange) pairs in tree order. `documentRange` is the
  /// span this fragment covers in the document space — `end - start`
  /// equals the fragment's plain-text length.
  final List<(TextLayoutClient, TextRange)> sources;

  /// Editable fragments in tree order — `editableMasks[i]` pairs with
  /// `editableSources[i]` using that editable's local offsets.
  final List<RenderEditableLayoutClient> editableSources;

  /// The [ViewportOffset] of every editable and scrollable viewport in
  /// the subtree — scrolling invalidates the rect cache without layout.
  final Set<ViewportOffset> viewportOffsets;

  /// Total document length in UTF-16 code units.
  int get length => sources.isEmpty ? 0 : sources.last.$2.end;

  /// Resolves [global] (document-space) into per-source local ranges,
  /// in tree order.
  Iterable<(TextLayoutClient, TextRange)> resolve(TextRange global) sync* {
    for (final (source, docRange) in sources) {
      if (docRange.start >= global.end) break;
      if (docRange.end <= global.start) continue;
      final length = docRange.end - docRange.start;
      final local = TextRange(
        start: (global.start - docRange.start).clamp(0, length),
        end: (global.end - docRange.start).clamp(0, length),
      );
      if (!local.isCollapsed) yield (source, local);
    }
  }
}
