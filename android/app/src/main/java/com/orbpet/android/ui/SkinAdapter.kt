package com.orbpet.android.ui

import android.graphics.Color
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import android.widget.ImageView
import android.widget.TextView
import androidx.core.content.ContextCompat
import androidx.recyclerview.widget.RecyclerView
import com.google.android.material.button.MaterialButton
import com.google.android.material.card.MaterialCardView
import com.orbpet.android.R
import com.orbpet.android.core.ColorChip
import com.orbpet.android.core.ExternalSkinPackMeta
import com.orbpet.android.core.SkinSpec
import com.orbpet.android.render.SpriteCellCache

sealed interface SkinListItem {
    data class Header(
        val title: String,
        val packToDelete: ExternalSkinPackMeta? = null
    ) : SkinListItem

    data class SkinRow(
        val spec: SkinSpec,
        val canDeleteStandalone: Boolean
    ) : SkinListItem
}

class SkinAdapter(
    private val spriteCache: SpriteCellCache,
    private val onSelectSkin: (SkinSpec) -> Unit,
    private val onDeleteStandalone: (SkinSpec) -> Unit,
    private val onDeletePack: (ExternalSkinPackMeta) -> Unit
) : RecyclerView.Adapter<RecyclerView.ViewHolder>() {

    private var items: List<SkinListItem> = emptyList()
    private var activeSkinId: String = ""
    private var activeChip: ColorChip = ColorChip.ORIGINAL

    fun submitData(newItems: List<SkinListItem>, selectedSkinId: String, chip: ColorChip) {
        items = newItems
        activeSkinId = selectedSkinId
        activeChip = chip
        notifyDataSetChanged()
    }

    override fun getItemViewType(position: Int): Int {
        return when (items[position]) {
            is SkinListItem.Header -> 0
            is SkinListItem.SkinRow -> 1
        }
    }

    override fun onCreateViewHolder(parent: ViewGroup, viewType: Int): RecyclerView.ViewHolder {
        val inflater = LayoutInflater.from(parent.context)
        return if (viewType == 0) {
            HeaderVH(inflater.inflate(R.layout.item_skin_header, parent, false))
        } else {
            RowVH(inflater.inflate(R.layout.item_skin_row, parent, false))
        }
    }

    override fun onBindViewHolder(holder: RecyclerView.ViewHolder, position: Int) {
        when (val item = items[position]) {
            is SkinListItem.Header -> (holder as HeaderVH).bind(item, onDeletePack)
            is SkinListItem.SkinRow -> (holder as RowVH).bind(
                item = item,
                isActive = item.spec.id == activeSkinId,
                chip = activeChip,
                spriteCache = spriteCache,
                onSelect = onSelectSkin,
                onDelete = onDeleteStandalone
            )
        }
    }

    override fun getItemCount(): Int = items.size

    private class HeaderVH(view: View) : RecyclerView.ViewHolder(view) {
        private val tvTitle: TextView = view.findViewById(R.id.tvHeaderTitle)
        private val btnDeletePack: MaterialButton = view.findViewById(R.id.btnDeletePack)

        fun bind(item: SkinListItem.Header, onDeletePack: (ExternalSkinPackMeta) -> Unit) {
            tvTitle.text = item.title
            if (item.packToDelete != null) {
                btnDeletePack.visibility = View.VISIBLE
                btnDeletePack.setOnClickListener { onDeletePack(item.packToDelete) }
            } else {
                btnDeletePack.visibility = View.GONE
                btnDeletePack.setOnClickListener(null)
            }
        }
    }

    private class RowVH(view: View) : RecyclerView.ViewHolder(view) {
        private val card: MaterialCardView = view.findViewById(R.id.cardSkinRow)
        private val ivThumb: ImageView = view.findViewById(R.id.ivSkinThumb)
        private val tvName: TextView = view.findViewById(R.id.tvSkinName)
        private val tvMeta: TextView = view.findViewById(R.id.tvSkinMeta)
        private val tvBadge: TextView = view.findViewById(R.id.tvActiveBadge)
        private val btnDelete: MaterialButton = view.findViewById(R.id.btnDeleteSkin)

        fun bind(
            item: SkinListItem.SkinRow,
            isActive: Boolean,
            chip: ColorChip,
            spriteCache: SpriteCellCache,
            onSelect: (SkinSpec) -> Unit,
            onDelete: (SkinSpec) -> Unit
        ) {
            val spec = item.spec
            tvName.text = spec.name
            val dirDesc = when {
                spec.rows >= 6 -> "6向动画"
                spec.rows == 2 -> "待机/行走"
                else -> "单行镜像"
            }
            val fpsText = "${spec.effectiveFps().toInt()}fps"
            val soundBadge = if (spec.soundsDir.isNotBlank()) " · 自定义音效" else ""
            tvMeta.text = "$dirDesc · ${spec.cols}帧 · $fpsText$soundBadge"

            val displayChip = if (isActive) chip else ColorChip.ORIGINAL
            val thumbTag = "${spec.id}:${displayChip.id}"
            ivThumb.tag = thumbTag
            val cached = spriteCache.getCachedThumbnail(spec, displayChip, 96)
            if (cached != null) {
                ivThumb.setImageBitmap(cached)
            } else {
                ivThumb.setImageDrawable(null)
                spriteCache.getThumbnailAsync(spec, displayChip, 96) { bmp ->
                    if (ivThumb.tag == thumbTag && bmp != null) {
                        ivThumb.setImageBitmap(bmp)
                    }
                }
            }

            tvBadge.visibility = if (isActive) View.VISIBLE else View.GONE
            val strokeColor = if (isActive) {
                ContextCompat.getColor(itemView.context, R.color.orb_primary)
            } else {
                ContextCompat.getColor(itemView.context, R.color.orb_stroke)
            }
            card.strokeColor = strokeColor
            card.strokeWidth = if (isActive) 3 else 1
            card.setCardBackgroundColor(
                if (isActive) Color.rgb(31, 46, 78)
                else ContextCompat.getColor(itemView.context, R.color.orb_surface_alt)
            )

            card.setOnClickListener { onSelect(spec) }

            if (item.canDeleteStandalone) {
                btnDelete.visibility = View.VISIBLE
                btnDelete.setOnClickListener { onDelete(spec) }
            } else {
                btnDelete.visibility = View.GONE
                btnDelete.setOnClickListener(null)
            }
        }
    }
}
