class AddNextMatchToMatches < ActiveRecord::Migration[8.1]
  def change
    # 勝者が入る次の試合と、その枠("player1" / "player2")。決勝は空。
    add_reference :matches, :next_match, foreign_key: { to_table: :matches }, null: true
    add_column :matches, :next_slot, :string
  end
end
