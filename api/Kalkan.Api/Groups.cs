using Kalkan.Api.Data;
using Microsoft.EntityFrameworkCore;

namespace Kalkan.Api;

/// <summary>Grup işlemlerinin ortak adımları. Kaydetmek (SaveChanges) çağırana aittir.</summary>
public static class Groups
{
    public static GroupEvent Log(KalkanDb db, Member member, string title, string? actor = null)
    {
        var entry = new GroupEvent
        {
            GroupId = member.GroupId,
            MemberId = member.Id,
            MemberName = member.Name,
            Title = title,
            ActorName = actor,
            Shared = true,
        };
        db.Events.Add(entry);
        return entry;
    }

    /// <summary>
    /// Daveti kuyruğa koyar. Metinde seçenek yoktur; düğme ya da numaralı seçenekleri bot ekler.
    /// </summary>
    public static void Invite(KalkanDb db, Member member, string inviter)
    {
        var who = inviter.Length > 0 ? inviter : "Bir yakınınız";
        db.Outbox.Add(new OutboxItem
        {
            MemberId = member.Id,
            Text = $"Merhaba, ben Dolandırıcılık Kalkanı. {who} sizi koruma grubuna eklemek istiyor. "
                + "Şüpheli bir mesaj çıkarsa grubun yöneticisine kısa bir özet göndermemizi onaylıyor musunuz? "
                + "Mesajınızın kendisi paylaşılmaz.",
        });
    }

    /// <summary>
    /// Kişiyi ve numarasını siler. Uyarı özetleri de silinir; grup kayıtlarında yalnızca ad kalır.
    /// </summary>
    public static async Task Remove(KalkanDb db, Member member, string title, string? actor = null)
    {
        var events = await db.Events.Where(e => e.MemberId == member.Id).ToListAsync();
        db.Events.RemoveRange(events.Where(e => e.Level is not null));
        foreach (var entry in events.Where(e => e.Level is null)) entry.MemberId = null;

        Log(db, member, title, actor).MemberId = null;
        db.Members.Remove(member);
    }

    public static Task<int> ProtectedCount(KalkanDb db, string groupId) =>
        db.Members.CountAsync(m => m.GroupId == groupId && m.Role == Roles.Protected);
}
