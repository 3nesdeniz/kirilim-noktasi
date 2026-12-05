using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Storage.ValueConversion;

namespace Kalkan.Api.Data;

public sealed class KalkanDb(DbContextOptions<KalkanDb> options) : DbContext(options)
{
    public DbSet<Group> Groups => Set<Group>();
    public DbSet<Member> Members => Set<Member>();
    public DbSet<Declaration> Declarations => Set<Declaration>();
    public DbSet<OutboxItem> Outbox => Set<OutboxItem>();
    public DbSet<GroupEvent> Events => Set<GroupEvent>();
    public DbSet<Indicator> Indicators => Set<Indicator>();
    public DbSet<Session> Sessions => Set<Session>();
    public DbSet<Agreement> Agreements => Set<Agreement>();
    public DbSet<FlaggedNumber> FlaggedNumbers => Set<FlaggedNumber>();

    protected override void ConfigureConventions(ModelConfigurationBuilder builder) =>
        builder.Properties<DateTime>().HaveConversion<UtcConverter>();

    protected override void OnModelCreating(ModelBuilder model)
    {
        model.Entity<Session>().HasKey(s => s.TokenHash);
        model.Entity<FlaggedNumber>().HasKey(n => n.Hash);
        model.Entity<Agreement>().HasIndex(a => a.PhoneHash);
        model.Entity<Member>(member =>
        {
            member.HasIndex(m => m.Phone).IsUnique();
            member.HasIndex(m => m.PhoneHash).IsUnique();
            member.HasOne(m => m.Group).WithMany(g => g.Members)
                .HasForeignKey(m => m.GroupId).OnDelete(DeleteBehavior.Cascade);
        });
        model.Entity<Declaration>()
            .HasOne<Member>().WithMany().HasForeignKey(d => d.MemberId).OnDelete(DeleteBehavior.Cascade);
        model.Entity<OutboxItem>()
            .HasOne<Member>().WithMany().HasForeignKey(o => o.MemberId).OnDelete(DeleteBehavior.Cascade);
        model.Entity<GroupEvent>(e =>
        {
            e.HasIndex(x => new { x.GroupId, x.At });
            e.HasOne<Group>().WithMany().HasForeignKey(x => x.GroupId).OnDelete(DeleteBehavior.Cascade);
            e.HasOne<Member>().WithMany().HasForeignKey(x => x.MemberId).OnDelete(DeleteBehavior.SetNull);
        });
        model.Entity<Indicator>(i =>
        {
            i.HasIndex(x => new { x.Kind, x.Hash });
            i.HasOne<GroupEvent>().WithMany().HasForeignKey(x => x.EventId).OnDelete(DeleteBehavior.Cascade);
        });
    }

    /// <summary>SQLite saat dilimi tutmaz; okunan değer UTC sayılır.</summary>
    private sealed class UtcConverter() : ValueConverter<DateTime, DateTime>(
        value => value, value => DateTime.SpecifyKind(value, DateTimeKind.Utc));
}
