module ApplicationHelper
  def sidebar_nav_item_class(active)
    base = "group flex items-center justify-between gap-2.5 rounded-lg px-2.5 py-2 text-[14px] font-medium transition-colors"
    if active
      "#{base} bg-am-accent-soft text-am-accent-text"
    else
      "#{base} text-am-text hover:bg-am-fill"
    end
  end

  def disc_collection_counts
    return collection_counts if respond_to?(:collection_counts)

    { total: 0, vinyl: 0, cd: 0 }
  end

  def user_initials(email)
    return "D" if email.blank?

    email.to_s.strip.first.upcase
  end
end
